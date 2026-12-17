--=====================================================================================================
--                                        drg spRuleVersion_Build
--=====================================================================================================
-- Purpose:  Builds the typed rule tables (drg.*) of one version from the raw annex tables. All or
--           nothing: one transaction, any error rolls back and is raised to the pipeline.
--           Source duplicates keep the first row (lowest RowNum); test.spRuleVersion_Check reports them.
--           Annex C quirks handled here:
--             A1  a code can sit in two MDCs (12 male / 13 female), so the key is code + MDC
--             B3  Excel stored some ICD-9 codes as numbers (0040 -> 40): leading zeros restored only
--                 when a known code matches, otherwise kept as written and reported as unresolved
--           Flowchart rules: conditions 'A & B & C' split into rows, each parsed into type, operator,
--           codes and number. Malformed or unknown ones are kept and reported by the checks.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
-- 2026-12-17  Jay Jorney Pua          Added drg.FlowRule and drg.FlowRuleCondition.
-- 2026-12-17  Jay Jorney Pua          Added drg.TraumaSite.
-- 2026-12-17  Jay Jorney Pua          Added drg.FlowRuleConditionCode and drg.PcclRule for the grouper.
--=====================================================================================================
CREATE OR ALTER PROCEDURE drg.spRuleVersion_Build
    @ID_RuleVersion     INT
AS BEGIN
    SET NOCOUNT ON
    SET XACT_ABORT ON

    BEGIN TRY
        BEGIN TRANSACTION

        DELETE FROM drg.Diagnosis WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.ProcedureMap WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.ProcedurePdc WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.DiagnosisPdc WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.DiagnosisAx WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.ProcedureAx WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.DaggerAsterisk WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.CcExclusion WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.CcRow WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.DcColumn WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.CclMatrix WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.PcclTable WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.Combination WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.ErrorCode WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.TraumaSite WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.FlowRuleConditionCode WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.FlowRuleCondition WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.PcclRule WHERE ID_RuleVersion = @ID_RuleVersion
        DELETE FROM drg.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion

        ;WITH ranked AS
        (
            SELECT Icd10
              , RIGHT('0' + Mdc, 2) AS Mdc
              , Description
              , AcceptablePdx
              , ApplicableSex
              , MinAge
              , MaxAge
              , MinAgeDays
              , ROW_NUMBER() OVER (PARTITION BY Icd10, RIGHT('0' + Mdc, 2) ORDER BY RowNum) AS RowRank
            FROM annex.C_A1
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND Icd10 IS NOT NULL
                AND Mdc IS NOT NULL
        )
        INSERT INTO drg.Diagnosis (ID_RuleVersion, Icd10, Mdc, Description, AcceptablePdx, Sex, MinAge, MaxAge, MinAgeDays)
        SELECT @ID_RuleVersion
          , Icd10
          , Mdc
          , LEFT(Description, 400)
          , CASE WHEN AcceptablePdx = 'Yes' THEN 1 ELSE 0 END
          , CASE ApplicableSex WHEN 'Male' THEN 'M' WHEN 'Female' THEN 'F' END
          , TRY_CAST(MinAge AS INT)
          , TRY_CAST(MaxAge AS INT)
          , TRY_CAST(MinAgeDays AS INT)
        FROM ranked
        WHERE RowRank = 1

        INSERT INTO drg.ProcedureMap (ID_RuleVersion, RvsCode, Icd9, ValidSex)
        SELECT @ID_RuleVersion
          , a.RvsCode
          , TRIM(s.value)
          , MIN(CASE a.ValidSex WHEN 'M' THEN 'M' WHEN 'F' THEN 'F' END)
        FROM annex.C_A2 AS a
        CROSS APPLY STRING_SPLIT(a.Icd9Codes, ',') AS s
        WHERE a.ID_RuleVersion = @ID_RuleVersion
            AND a.RvsCode IS NOT NULL
            AND TRIM(s.value) <> ''
        GROUP BY a.RvsCode, TRIM(s.value)

        INSERT INTO drg.ProcedurePdc (ID_RuleVersion, Icd9, Mdc, Pdc, HierarchyScore)
        SELECT @ID_RuleVersion
          , Icd9
          , RIGHT('0' + Mdc, 2)
          , Pdc
          , MIN(TRY_CAST(HierarchyScore AS INT))
        FROM annex.C_B1
        WHERE ID_RuleVersion = @ID_RuleVersion
            AND Icd9 IS NOT NULL
            AND Mdc IS NOT NULL
            AND Pdc IS NOT NULL
        GROUP BY Icd9, RIGHT('0' + Mdc, 2), Pdc

        INSERT INTO drg.DiagnosisPdc (ID_RuleVersion, Mdc, Icd10, Pdc)
        SELECT @ID_RuleVersion, Mdc, Icd10, Pdc
        FROM annex.B_PdxPdc
        WHERE ID_RuleVersion = @ID_RuleVersion

        INSERT INTO drg.TraumaSite (ID_RuleVersion, Icd10, Site)
        SELECT @ID_RuleVersion, Icd10, TRY_CAST(Site AS TINYINT)
        FROM annex.B_TraumaSite
        WHERE ID_RuleVersion = @ID_RuleVersion
            AND TRY_CAST(Site AS TINYINT) BETWEEN 0 AND 8

        INSERT INTO drg.DiagnosisAx (ID_RuleVersion, Icd10, Ax)
        SELECT DISTINCT @ID_RuleVersion, Icd10, MedicalAx
        FROM annex.C_B2
        WHERE ID_RuleVersion = @ID_RuleVersion
            AND Icd10 IS NOT NULL
            AND MedicalAx IS NOT NULL

        -- known ICD-9 codes once, indexed (a CTE here was re-scanned per row)
        DROP TABLE IF EXISTS #KnownIcd9
        CREATE TABLE #KnownIcd9 (Icd9 VARCHAR(10) NOT NULL PRIMARY KEY)

        INSERT INTO #KnownIcd9 (Icd9)
        SELECT Icd9 FROM drg.ProcedurePdc WHERE ID_RuleVersion = @ID_RuleVersion
        UNION
        SELECT Icd9 FROM drg.ProcedureMap WHERE ID_RuleVersion = @ID_RuleVersion

        ;WITH candidates AS
        (
            SELECT b.Icd9Raw
              , b.ProcedureAx
              , CASE
                    WHEN b.Icd9Raw LIKE '%[^0-9]%' OR LEN(b.Icd9Raw) >= 4 THEN b.Icd9Raw
                    WHEN k4.Icd9 IS NOT NULL THEN k4.Icd9
                    WHEN k3.Icd9 IS NOT NULL THEN k3.Icd9
                    ELSE b.Icd9Raw
                END AS Icd9
            FROM annex.C_B3 AS b
            LEFT JOIN #KnownIcd9 AS k4 ON k4.Icd9 = RIGHT('0000' + b.Icd9Raw, 4)
            LEFT JOIN #KnownIcd9 AS k3 ON k3.Icd9 = RIGHT('000' + b.Icd9Raw, 3)
            WHERE b.ID_RuleVersion = @ID_RuleVersion
                AND b.Icd9Raw IS NOT NULL
                AND b.ProcedureAx IS NOT NULL
        )
        INSERT INTO drg.ProcedureAx (ID_RuleVersion, Icd9, Ax, Icd9Raw, IsRepaired)
        SELECT @ID_RuleVersion
          , Icd9
          , ProcedureAx
          , MIN(Icd9Raw)
          , MAX(CASE WHEN Icd9 <> Icd9Raw THEN 1 ELSE 0 END)
        FROM candidates
        GROUP BY Icd9, ProcedureAx

        INSERT INTO drg.DaggerAsterisk (ID_RuleVersion, Dagger, Asterisk)
        SELECT DISTINCT @ID_RuleVersion, Dagger, Asterisk
        FROM annex.C_A4
        WHERE ID_RuleVersion = @ID_RuleVersion
            AND Dagger IS NOT NULL
            AND Asterisk IS NOT NULL

        INSERT INTO drg.CcExclusion (ID_RuleVersion, CcCode, PdxExcluded)
        SELECT DISTINCT @ID_RuleVersion, CcCode, PdxExcluded
        FROM annex.C_C1
        WHERE ID_RuleVersion = @ID_RuleVersion
            AND CcCode IS NOT NULL
            AND PdxExcluded IS NOT NULL

        ;WITH ranked AS
        (
            SELECT CcCode
              , TRY_CAST(CcRow AS INT) AS CcRow
              , ROW_NUMBER() OVER (PARTITION BY CcCode ORDER BY RowNum) AS RowRank
            FROM annex.C_C2
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND CcCode IS NOT NULL
                AND TRY_CAST(CcRow AS INT) IS NOT NULL
        )
        INSERT INTO drg.CcRow (ID_RuleVersion, CcCode, CcRow)
        SELECT @ID_RuleVersion, CcCode, CcRow
        FROM ranked
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT Dc
              , Description
              , TRY_CAST(DcColumn AS INT) AS DcColumn
              , ROW_NUMBER() OVER (PARTITION BY Dc ORDER BY RowNum) AS RowRank
            FROM annex.C_C3
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND Dc IS NOT NULL
                AND TRY_CAST(DcColumn AS INT) IS NOT NULL
        )
        INSERT INTO drg.DcColumn (ID_RuleVersion, Dc, Description, DcColumn)
        SELECT @ID_RuleVersion, Dc, LEFT(Description, 400), DcColumn
        FROM ranked
        WHERE RowRank = 1

        -- C4: each cell holds 10 CCL digits for 10 DC columns (1-10, 11-20, ...)
        ;WITH digits AS
        (
            SELECT TRY_CAST(c.CcRow AS INT) AS CcRow
              , (chunk.ChunkNo - 1) * 10 + pos.Pos AS DcColumn
              , TRY_CAST(SUBSTRING(chunk.Digits, pos.Pos, 1) AS TINYINT) AS Ccl
              , ROW_NUMBER() OVER (PARTITION BY c.CcRow, (chunk.ChunkNo - 1) * 10 + pos.Pos ORDER BY c.RowNum) AS RowRank
            FROM annex.C_C4 AS c
            CROSS APPLY (VALUES (1, c.Col01), (2, c.Col02), (3, c.Col03), (4, c.Col04), (5, c.Col05)
                              , (6, c.Col06), (7, c.Col07), (8, c.Col08), (9, c.Col09), (10, c.Col10)) AS chunk (ChunkNo, Digits)
            CROSS JOIN (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10)) AS pos (Pos)
            WHERE c.ID_RuleVersion = @ID_RuleVersion
                AND TRY_CAST(c.CcRow AS INT) IS NOT NULL
                AND pos.Pos <= LEN(chunk.Digits)
        )
        INSERT INTO drg.CclMatrix (ID_RuleVersion, CcRow, DcColumn, Ccl)
        SELECT @ID_RuleVersion, CcRow, DcColumn, Ccl
        FROM digits
        WHERE RowRank = 1
            AND Ccl IS NOT NULL

        ;WITH ranked AS
        (
            SELECT CONCAT_WS(',', Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6) AS CclList
              , TRY_CAST(Pccl AS TINYINT) AS Pccl
              , RowNum
            FROM annex.C_C5
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND TRY_CAST(Pccl AS TINYINT) IS NOT NULL
        )
        , deduped AS
        (
            SELECT CclList
              , Pccl
              , ROW_NUMBER() OVER (PARTITION BY CclList ORDER BY RowNum) AS RowRank
            FROM ranked
        )
        INSERT INTO drg.PcclTable (ID_RuleVersion, CclList, Pccl)
        SELECT @ID_RuleVersion, CclList, Pccl
        FROM deduped
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT CONCAT_WS(',', Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6) AS CclList
              , TRY_CAST(Pccl AS TINYINT) AS Pccl
              , ISNULL(TRY_CAST(Ccl1 AS TINYINT), 0) AS Ccl1
              , ISNULL(TRY_CAST(Ccl2 AS TINYINT), 0) AS Ccl2
              , ISNULL(TRY_CAST(Ccl3 AS TINYINT), 0) AS Ccl3
              , ISNULL(TRY_CAST(Ccl4 AS TINYINT), 0) AS Ccl4
              , ISNULL(TRY_CAST(Ccl5 AS TINYINT), 0) AS Ccl5
              , ISNULL(TRY_CAST(Ccl6 AS TINYINT), 0) AS Ccl6
              , ROW_NUMBER() OVER (PARTITION BY CONCAT_WS(',', Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6) ORDER BY RowNum) AS RowRank
            FROM annex.C_C5
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND TRY_CAST(Pccl AS TINYINT) IS NOT NULL
        )
        INSERT INTO drg.PcclRule (ID_RuleVersion, CclList, Pccl, Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6)
        SELECT @ID_RuleVersion, CclList, Pccl, Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6
        FROM ranked
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT Drg
              , DrgName
              , DrgType
              , Dc
              , Mdc
              , ROW_NUMBER() OVER (PARTITION BY Drg ORDER BY RowNum) AS RowRank
            FROM annex.C_D1
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND LEN(Drg) = 5
                AND LEN(Dc) = 4
        )
        INSERT INTO drg.Drg (ID_RuleVersion, Drg, DrgName, DrgType, Dc, Mdc)
        SELECT @ID_RuleVersion
          , Drg
          , LEFT(ISNULL(DrgName, ''), 400)
          , ISNULL(DrgType, '')
          , Dc
          , RIGHT('0' + Mdc, 2)
        FROM ranked
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT CombiCode
              , Code1
              , Code2
              , ROW_NUMBER() OVER (PARTITION BY CombiCode ORDER BY RowNum) AS RowRank
            FROM annex.C_Combi
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND CombiCode IS NOT NULL
                AND Code1 IS NOT NULL
                AND Code2 IS NOT NULL
        )
        INSERT INTO drg.Combination (ID_RuleVersion, CombiCode, Code1, Code2)
        SELECT @ID_RuleVersion, CombiCode, Code1, Code2
        FROM ranked
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT Code
              , Description
              , Solution
              , ROW_NUMBER() OVER (PARTITION BY Code ORDER BY RowNum) AS RowRank
            FROM annex.C_A3
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND Code IS NOT NULL
        )
        INSERT INTO drg.ErrorCode (ID_RuleVersion, Code, Description, Solution)
        SELECT @ID_RuleVersion, Code, LEFT(Description, 400), LEFT(Solution, 1000)
        FROM ranked
        WHERE RowRank = 1

        ;WITH ranked AS
        (
            SELECT RIGHT('0' + TRIM(Mdc), 2) AS Mdc
              , TRY_CAST(Seq AS INT) AS Seq
              , TRIM(Section) AS Section
              , TRIM(ISNULL(Conditions, '')) AS Conditions
              , TRIM(ResultType) AS ResultType
              , NULLIF(TRIM(Result), '') AS Result
              , TRY_CAST(SourcePage AS INT) AS SourcePage
              , NULLIF(TRIM(Note), '') AS Note
              , ROW_NUMBER() OVER (PARTITION BY RIGHT('0' + TRIM(Mdc), 2), TRY_CAST(Seq AS INT) ORDER BY RowNum) AS RowRank
            FROM annex.FlowRule
            WHERE ID_RuleVersion = @ID_RuleVersion
                AND TRIM(Mdc) LIKE '[0-9]%'
                AND LEN(TRIM(Mdc)) <= 2
                AND TRY_CAST(Seq AS INT) IS NOT NULL
                AND NULLIF(TRIM(Section), '') IS NOT NULL
                AND NULLIF(TRIM(ResultType), '') IS NOT NULL
        )
        INSERT INTO drg.FlowRule (ID_RuleVersion, Mdc, Seq, Section, Conditions, ResultType, Result, SourcePage, Note, IsOpen)
        SELECT @ID_RuleVersion
          , Mdc
          , Seq
          , LEFT(Section, 20)
          , Conditions
          , LEFT(ResultType, 20)
          , LEFT(Result, 10)
          , SourcePage
          , LEFT(Note, 400)
          , CASE WHEN ResultType = 'UnrelatedOr' THEN 1 ELSE 0 END
        FROM ranked
        WHERE RowRank = 1

        -- 'ProcAx=99PDX & LosDays>=21' -> one row per condition; 'Type<op>Arg', count types 'Type=Codes<op>N'
        ;WITH parsed AS
        (
            SELECT r.Mdc
              , r.Seq
              , a.Cond
              , c.ConditionType
              , d.Op1
              , e.Arg
              , f.Q
              , h.Op2
              , g.Rest2
            FROM drg.FlowRule AS r
            CROSS APPLY STRING_SPLIT(REPLACE(r.Conditions, ' & ', '&'), '&') AS s
            CROSS APPLY (SELECT TRIM(s.value) AS Cond) AS a
            CROSS APPLY (SELECT PATINDEX('%[<>=]%', a.Cond) AS P) AS b
            CROSS APPLY (SELECT CASE WHEN b.P = 0 THEN a.Cond ELSE LEFT(a.Cond, b.P - 1) END AS ConditionType
                              , CASE WHEN b.P > 0 THEN SUBSTRING(a.Cond, b.P, 200) END AS Rest) AS c
            CROSS APPLY (SELECT CASE WHEN c.Rest LIKE '>=%' THEN '>=' WHEN c.Rest LIKE '<=%' THEN '<=' ELSE LEFT(c.Rest, 1) END AS Op1) AS d
            CROSS APPLY (SELECT SUBSTRING(c.Rest, LEN(d.Op1) + 1, 200) AS Arg) AS e
            CROSS APPLY (SELECT PATINDEX('%[<>]%', e.Arg) AS Q) AS f
            CROSS APPLY (SELECT CASE WHEN f.Q > 0 THEN SUBSTRING(e.Arg, f.Q, 200) END AS Rest2) AS g
            CROSS APPLY (SELECT CASE WHEN g.Rest2 LIKE '>=%' THEN '>=' WHEN g.Rest2 LIKE '<=%' THEN '<=' ELSE LEFT(g.Rest2, 1) END AS Op2) AS h
            WHERE r.ID_RuleVersion = @ID_RuleVersion
                AND TRIM(s.value) <> ''
        )
        , typed AS
        (
            SELECT p.Mdc
              , p.Seq
              , p.Cond
              , p.ConditionType
              , CASE WHEN t.ArgKind = 'CountCodes' THEN p.Op2 ELSE p.Op1 END AS Operator
              , CASE
                    WHEN t.ArgKind = 'Codes' THEN p.Arg
                    WHEN t.ArgKind = 'CountCodes' AND p.Q > 1 THEN LEFT(p.Arg, p.Q - 1)
                END AS Codes
              , CASE
                    WHEN t.ArgKind = 'Number' THEN TRY_CAST(p.Arg AS INT)
                    WHEN t.ArgKind = 'CountCodes' THEN TRY_CAST(SUBSTRING(p.Rest2, LEN(p.Op2) + 1, 20) AS INT)
                END AS Number
              -- unknown types keep their argument as text so the check can show it
              , CASE WHEN t.ConditionType IS NULL THEN p.Arg END AS UnknownArg
            FROM parsed AS p
            LEFT JOIN drg.ConditionType AS t ON t.ConditionType = p.ConditionType
        )
        INSERT INTO drg.FlowRuleCondition (ID_RuleVersion, Mdc, Seq, CondNo, ConditionText, ConditionType, Operator, Codes, Number)
        SELECT @ID_RuleVersion
          , Mdc
          , Seq
          , ROW_NUMBER() OVER (PARTITION BY Mdc, Seq ORDER BY ConditionType, Cond)
          , LEFT(Cond, 200)
          , LEFT(ConditionType, 30)
          , Operator
          , LEFT(COALESCE(Codes, UnknownArg), 200)
          , Number
        FROM typed

        INSERT INTO drg.FlowRuleConditionCode (ID_RuleVersion, Mdc, Seq, CondNo, Code)
        SELECT DISTINCT rule_condition.ID_RuleVersion
          , rule_condition.Mdc
          , rule_condition.Seq
          , rule_condition.CondNo
          , LEFT(TRIM(split_code.value), 10)
        FROM drg.FlowRuleCondition AS rule_condition
        JOIN drg.ConditionType AS condition_type ON condition_type.ConditionType = rule_condition.ConditionType
        CROSS APPLY STRING_SPLIT(rule_condition.Codes, '|') AS split_code
        WHERE rule_condition.ID_RuleVersion = @ID_RuleVersion
            AND condition_type.ArgKind IN ('Codes', 'CountCodes')
            AND TRIM(split_code.value) <> ''

        UPDATE r
        SET IsOpen = 1
        FROM drg.FlowRule AS r
        WHERE r.ID_RuleVersion = @ID_RuleVersion
            AND EXISTS (SELECT 1
                        FROM drg.FlowRuleCondition AS c
                        JOIN drg.ConditionType AS t ON t.ConditionType = c.ConditionType
                        WHERE c.ID_RuleVersion = r.ID_RuleVersion
                            AND c.Mdc = r.Mdc
                            AND c.Seq = r.Seq
                            AND t.SourceMissing = 1)

        UPDATE pipeline.RuleVersion
        SET Status = 'Built'
          , StatusDate = SYSUTCDATETIME()
        WHERE ID = @ID_RuleVersion

        COMMIT TRANSACTION
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION
        ;THROW
    END CATCH
END
GO
