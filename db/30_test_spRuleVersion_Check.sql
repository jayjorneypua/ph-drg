--=====================================================================================================
--                                        test spRuleVersion_Check
--=====================================================================================================
-- Purpose:  Data quality checks and official values from the PH-DRG Implementation Manual (May 2026)
--           for one rule version. Error with FailedRows > 0 blocks activation, Warning is reported.
--           Results are saved in test.CheckResult and returned, failures first.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
-- 2026-12-17  Jay Jorney Pua          Added the flowchart rule checks (section 4).
-- 2026-12-17  Jay Jorney Pua          Added the MDC 24 trauma site checks.
-- 2026-12-18  Jay Jorney Pua          B3_Icd9Unresolved replaced by B3_Icd9FixMissing (Error) and
--                                     B3_Icd9FixReviewed (Warning): codes come from data\icd9_b3_fix.csv.
--=====================================================================================================
CREATE OR ALTER PROCEDURE test.spRuleVersion_Check
    @ID_RuleVersion     INT
AS BEGIN
    SET NOCOUNT ON

    DECLARE @Result TABLE (CheckName VARCHAR(100) PRIMARY KEY, Severity VARCHAR(10), FailedRows INT, Detail NVARCHAR(1000))
    DECLARE @ID_Previous INT =
    (
        SELECT MAX(ID)
        FROM pipeline.RuleVersion
        WHERE Status = 'Active'
            AND ID <> @ID_RuleVersion
    )

    -- 1. row counts: nothing empty, no swing over 25% vs the previous Active version
    ;WITH counts AS
    (
        SELECT 'Diagnosis' AS TableName, ID_RuleVersion, COUNT(*) AS RowTotal FROM drg.Diagnosis GROUP BY ID_RuleVersion
        UNION ALL SELECT 'ProcedureMap', ID_RuleVersion, COUNT(*) FROM drg.ProcedureMap GROUP BY ID_RuleVersion
        UNION ALL SELECT 'ProcedurePdc', ID_RuleVersion, COUNT(*) FROM drg.ProcedurePdc GROUP BY ID_RuleVersion
        UNION ALL SELECT 'DiagnosisPdc', ID_RuleVersion, COUNT(*) FROM drg.DiagnosisPdc GROUP BY ID_RuleVersion
        UNION ALL SELECT 'DiagnosisAx', ID_RuleVersion, COUNT(*) FROM drg.DiagnosisAx GROUP BY ID_RuleVersion
        UNION ALL SELECT 'ProcedureAx', ID_RuleVersion, COUNT(*) FROM drg.ProcedureAx GROUP BY ID_RuleVersion
        UNION ALL SELECT 'DaggerAsterisk', ID_RuleVersion, COUNT(*) FROM drg.DaggerAsterisk GROUP BY ID_RuleVersion
        UNION ALL SELECT 'CcExclusion', ID_RuleVersion, COUNT(*) FROM drg.CcExclusion GROUP BY ID_RuleVersion
        UNION ALL SELECT 'CcRow', ID_RuleVersion, COUNT(*) FROM drg.CcRow GROUP BY ID_RuleVersion
        UNION ALL SELECT 'DcColumn', ID_RuleVersion, COUNT(*) FROM drg.DcColumn GROUP BY ID_RuleVersion
        UNION ALL SELECT 'CclMatrix', ID_RuleVersion, COUNT(*) FROM drg.CclMatrix GROUP BY ID_RuleVersion
        UNION ALL SELECT 'PcclTable', ID_RuleVersion, COUNT(*) FROM drg.PcclTable GROUP BY ID_RuleVersion
        UNION ALL SELECT 'Drg', ID_RuleVersion, COUNT(*) FROM drg.Drg GROUP BY ID_RuleVersion
        UNION ALL SELECT 'FlowRule', ID_RuleVersion, COUNT(*) FROM drg.FlowRule GROUP BY ID_RuleVersion
        UNION ALL SELECT 'TraumaSite', ID_RuleVersion, COUNT(*) FROM drg.TraumaSite GROUP BY ID_RuleVersion
    )
    , table_names AS
    (
        SELECT TableName FROM (VALUES ('Diagnosis'), ('ProcedureMap'), ('ProcedurePdc'), ('DiagnosisPdc'), ('DiagnosisAx')
            , ('ProcedureAx'), ('DaggerAsterisk'), ('CcExclusion'), ('CcRow'), ('DcColumn'), ('CclMatrix'), ('PcclTable'), ('Drg')
            , ('FlowRule'), ('TraumaSite')) AS t (TableName)
    )
    , compared AS
    (
        SELECT t.TableName
          , ISNULL(cur.RowTotal, 0) AS CurrentRows
          , prev.RowTotal AS PreviousRows
        FROM table_names AS t
        LEFT JOIN counts AS cur ON cur.TableName = t.TableName AND cur.ID_RuleVersion = @ID_RuleVersion
        LEFT JOIN counts AS prev ON prev.TableName = t.TableName AND prev.ID_RuleVersion = @ID_Previous
    )
    INSERT INTO @Result (CheckName, Severity, FailedRows, Detail)
    SELECT 'RowCount_' + TableName
      , 'Error'
      , CASE
            WHEN CurrentRows = 0 THEN 1
            WHEN PreviousRows IS NOT NULL AND ABS(CurrentRows - PreviousRows) > PreviousRows * 0.25 THEN 1
            ELSE 0
        END
      , CONCAT('rows ', CurrentRows, ', previous Active version ', ISNULL(CAST(PreviousRows AS VARCHAR(20)), 'none'))
    FROM compared

    -- 2. structure and duplicates
    INSERT INTO @Result SELECT 'DiagnosisPdc_PdcMatchesMdc', 'Error', COUNT(*), 'PDC must start with its MDC number'
    FROM drg.DiagnosisPdc
    WHERE ID_RuleVersion = @ID_RuleVersion
        AND Pdc NOT LIKE CAST(CAST(Mdc AS INT) AS VARCHAR(2)) + '[A-Z]%'

    INSERT INTO @Result SELECT 'A1_ConflictingDuplicates', 'Error', COUNT(*), 'same ICD-10 and MDC listed twice in A1 with different PDx flag, sex or ages'
    FROM
    (
        SELECT Icd10, Mdc
        FROM annex.C_A1
        WHERE ID_RuleVersion = @ID_RuleVersion
        GROUP BY Icd10, Mdc
        HAVING COUNT(DISTINCT CONCAT(AcceptablePdx, '|', ApplicableSex, '|', MinAge, '|', MaxAge)) > 1
    ) AS d

    INSERT INTO @Result SELECT 'C2_ConflictingDuplicates', 'Error', COUNT(*), 'same CC code with different CC rows in C2'
    FROM
    (
        SELECT CcCode
        FROM annex.C_C2
        WHERE ID_RuleVersion = @ID_RuleVersion
        GROUP BY CcCode
        HAVING COUNT(DISTINCT CcRow) > 1
    ) AS d

    INSERT INTO @Result SELECT 'D1_ConflictingDuplicates', 'Error', COUNT(*), 'same DRG listed twice in D1 with different DC'
    FROM
    (
        SELECT Drg
        FROM annex.C_D1
        WHERE ID_RuleVersion = @ID_RuleVersion
        GROUP BY Drg
        HAVING COUNT(DISTINCT Dc) > 1
    ) AS d

    -- same ICD-10 in two MDCs: 12/13 = picked by patient sex; other pairs have no stated rule, listed for review
    ;WITH multi_mdc AS
    (
        SELECT Icd10
          , STRING_AGG(Mdc, ',') WITHIN GROUP (ORDER BY Mdc) AS Mdcs
        FROM drg.Diagnosis
        WHERE ID_RuleVersion = @ID_RuleVersion
        GROUP BY Icd10
        HAVING COUNT(*) > 1
    )
    INSERT INTO @Result (CheckName, Severity, FailedRows, Detail)
    SELECT 'A1_CodeInMdc12And13', 'Warning', COUNT(CASE WHEN Mdcs = '12,13' THEN 1 END)
      , 'expected: MDC chosen by patient sex (12 male, 13 female)'
    FROM multi_mdc
    UNION ALL
    SELECT 'A1_CodeInOtherMdcPairs', 'Warning', COUNT(CASE WHEN Mdcs <> '12,13' THEN 1 END)
      , LEFT(ISNULL(STRING_AGG(CASE WHEN Mdcs <> '12,13' THEN CONCAT(Icd10, ' (', Mdcs, ')') END, ', '), ''), 1000)
    FROM multi_mdc

    INSERT INTO @Result SELECT 'DiagnosisPdc_MdcNotInA1', 'Warning', COUNT(*), 'Annex B puts the code in an MDC that Annex C A1 does not'
    FROM drg.DiagnosisPdc AS p
    WHERE p.ID_RuleVersion = @ID_RuleVersion
        AND EXISTS (SELECT 1 FROM drg.Diagnosis AS d WHERE d.ID_RuleVersion = p.ID_RuleVersion AND d.Icd10 = p.Icd10)
        AND NOT EXISTS (SELECT 1 FROM drg.Diagnosis AS d WHERE d.ID_RuleVersion = p.ID_RuleVersion AND d.Icd10 = p.Icd10 AND d.Mdc = p.Mdc)

    INSERT INTO @Result SELECT 'B3_Icd9Repaired', 'Warning', COUNT(*), 'B3 ICD-9 codes stored as numbers in Excel, leading zeros restored'
    FROM drg.ProcedureAx
    WHERE ID_RuleVersion = @ID_RuleVersion
        AND IsRepaired = 1

    -- a B3 code Excel may have cut must have a reviewed row in data\icd9_b3_fix.csv (otherwise its true code is unknown)
    INSERT INTO @Result SELECT 'B3_Icd9FixMissing', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CONCAT(b.Icd9Raw, ' ', b.ProcedureAx), ', '), ''), 1000)
    FROM annex.C_B3 AS b
    WHERE b.ID_RuleVersion = @ID_RuleVersion
        AND b.Icd9Raw NOT LIKE '%[^0-9]%'
        AND LEN(b.Icd9Raw) < 4
        AND b.ProcedureAx IS NOT NULL
        AND NOT EXISTS (SELECT 1
                        FROM annex.B3Icd9Fix AS fix
                        WHERE fix.ID_RuleVersion = b.ID_RuleVersion
                            AND fix.Icd9Raw = b.Icd9Raw
                            AND fix.ProcedureAx = b.ProcedureAx
                            AND ISNULL(fix.Description, N'') = ISNULL(b.Description, N''))

    INSERT INTO @Result SELECT 'B3_Icd9FixReviewed', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CONCAT(fix.Icd9, ' ', fix.Method), ', '), ''), 1000)
    FROM annex.B3Icd9Fix AS fix
    WHERE fix.ID_RuleVersion = @ID_RuleVersion
        AND fix.Method IN ('Reviewed', 'KeptAsWritten')

    INSERT INTO @Result SELECT 'C2_CcCodeNotInA1', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(c.CcCode, ', '), ''), 1000)
    FROM drg.CcRow AS c
    WHERE c.ID_RuleVersion = @ID_RuleVersion
        AND NOT EXISTS (SELECT 1 FROM drg.Diagnosis AS d WHERE d.ID_RuleVersion = c.ID_RuleVersion AND d.Icd10 = c.CcCode)

    INSERT INTO @Result SELECT 'D1_DcNotInC3', 'Warning', COUNT(DISTINCT g.Dc), 'D1 DCs with no CCL column in C3'
    FROM drg.Drg AS g
    WHERE g.ID_RuleVersion = @ID_RuleVersion
        AND NOT EXISTS (SELECT 1 FROM drg.DcColumn AS c WHERE c.ID_RuleVersion = g.ID_RuleVersion AND c.Dc = g.Dc)

    -- MDC 24 trauma sites: every significant body site 1-8 must have codes, else the multiple trauma rule breaks
    INSERT INTO @Result SELECT 'TraumaSite_EverySiteHasCodes', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(s.Site AS VARCHAR(MAX)), ', '), ''), 1000)
    FROM (VALUES (1), (2), (3), (4), (5), (6), (7), (8)) AS s (Site)
    WHERE NOT EXISTS (SELECT 1 FROM drg.TraumaSite AS t WHERE t.ID_RuleVersion = @ID_RuleVersion AND t.Site = s.Site)

    INSERT INTO @Result SELECT 'TraumaSite_NotInA1', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(t.Icd10 AS VARCHAR(MAX)), ', '), ''), 1000)
    FROM drg.TraumaSite AS t
    WHERE t.ID_RuleVersion = @ID_RuleVersion
        AND NOT EXISTS (SELECT 1 FROM drg.Diagnosis AS d WHERE d.ID_RuleVersion = t.ID_RuleVersion AND d.Icd10 = t.Icd10)

    -- 3. official values from the PH-DRG Implementation Manual (May 2026)
    INSERT INTO @Result SELECT 'Manual363_CcRowI500Is21', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.CcRow WHERE ID_RuleVersion = @ID_RuleVersion AND CcCode = 'I500' AND CcRow = 21) THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual363_Dc0452ColumnIs63', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.DcColumn WHERE ID_RuleVersion = @ID_RuleVersion AND Dc = '0452' AND DcColumn = 63) THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual363_CclRow21Col63Is3', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.CclMatrix WHERE ID_RuleVersion = @ID_RuleVersion AND CcRow = 21 AND DcColumn = 63 AND Ccl = 3) THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual363_I500NotExcludedByJ189', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.CcExclusion WHERE ID_RuleVersion = @ID_RuleVersion AND CcCode = 'I500' AND PdxExcluded = 'J189') THEN 1 ELSE 0 END, NULL
    INSERT INTO @Result SELECT 'Manual363_E119AndI10AreNotCc', 'Error'
      , (SELECT COUNT(*) FROM drg.CcRow WHERE ID_RuleVersion = @ID_RuleVersion AND CcCode IN ('E119', 'I10')), NULL
    INSERT INTO @Result SELECT 'Manual363_Dc0452Has5Drgs', 'Error'
      , CASE WHEN (SELECT COUNT(*) FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion AND Dc = '0452') = 5 THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual362_Dc0211Has3Drgs', 'Error'
      , CASE WHEN (SELECT COUNT(*) FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion AND Dc = '0211') = 3 THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual362_Rvs66987Maps1371And1341', 'Error'
      , 2 - (SELECT COUNT(*) FROM drg.ProcedureMap WHERE ID_RuleVersion = @ID_RuleVersion AND RvsCode = '66987' AND Icd9 IN ('1371', '1341')), NULL
    INSERT INTO @Result SELECT 'Manual_MdcOfH252J189S0271', 'Error'
      , 3 - (SELECT COUNT(*) FROM drg.Diagnosis WHERE ID_RuleVersion = @ID_RuleVersion
             AND ((Icd10 = 'H252' AND Mdc = '02') OR (Icd10 = 'J189' AND Mdc = '04') OR (Icd10 = 'S0271' AND Mdc = '01'))), NULL
    INSERT INTO @Result SELECT 'Manual_PdcJ189Is4CAndA000Is6G', 'Error'
      , 2 - (SELECT COUNT(*) FROM drg.DiagnosisPdc WHERE ID_RuleVersion = @ID_RuleVersion
             AND ((Icd10 = 'J189' AND Pdc = '4C') OR (Icd10 = 'A000' AND Pdc = '6G'))), NULL
    INSERT INTO @Result SELECT 'ManualBox2_DaggerA309AsteriskG630', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.DaggerAsterisk WHERE ID_RuleVersion = @ID_RuleVersion AND Dagger = 'A309' AND Asterisk = 'G630') THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'ManualBox5_Ccl3211IsPccl4', 'Error'
      , CASE WHEN EXISTS (SELECT 1 FROM drg.PcclTable WHERE ID_RuleVersion = @ID_RuleVersion AND CclList = '3,2,1,1' AND Pccl = 4) THEN 0 ELSE 1 END, NULL
    INSERT INTO @Result SELECT 'Manual_Drgs04523And02110And26549Exist', 'Error'
      , 3 - (SELECT COUNT(*) FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion AND Drg IN ('04523', '02110', '26549')), NULL

    -- 4. flowchart rules (data\flow_rules.csv): every rule loads, parses, and points at codes and
    --    results that exist in this version's Annex B and Annex C
    INSERT INTO @Result SELECT 'FlowRule_RawRowsNotBuilt', 'Error'
      , (SELECT COUNT(*) FROM annex.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion)
        - (SELECT COUNT(*) FROM drg.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion)
      , 'CSV rows dropped: duplicate MDC + Seq, or missing MDC, Seq, Section or ResultType'

    ;WITH bad AS
    (
        SELECT CONCAT(c.Mdc, '/', c.Seq, ' ', c.ConditionText) AS Item
        FROM drg.FlowRuleCondition AS c
        LEFT JOIN drg.ConditionType AS t ON t.ConditionType = c.ConditionType
        WHERE c.ID_RuleVersion = @ID_RuleVersion
            AND (t.ConditionType IS NULL
                OR (t.ArgKind = 'None' AND c.Operator IS NOT NULL)
                OR (t.ArgKind = 'Number' AND (c.Number IS NULL OR ISNULL(c.Operator, '') NOT IN ('=', '<', '<=', '>', '>=')))
                OR (t.ArgKind = 'Codes' AND (ISNULL(c.Codes, '') = '' OR ISNULL(c.Operator, '') <> '=' OR c.Codes LIKE '%[<>=]%'))
                OR (t.ArgKind = 'CountCodes' AND (ISNULL(c.Codes, '') = '' OR c.Number IS NULL OR ISNULL(c.Operator, '') NOT IN ('=', '<', '<=', '>', '>='))))
        UNION ALL
        SELECT CONCAT(r.Mdc, '/', r.Seq, ' (no conditions)')
        FROM drg.FlowRule AS r
        WHERE r.ID_RuleVersion = @ID_RuleVersion
            AND NOT EXISTS (SELECT 1 FROM drg.FlowRuleCondition AS c WHERE c.ID_RuleVersion = r.ID_RuleVersion AND c.Mdc = r.Mdc AND c.Seq = r.Seq)
    )
    INSERT INTO @Result SELECT 'FlowRule_BadCondition', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(Item AS NVARCHAR(MAX)), ', '), ''), 1000)
    FROM bad

    ;WITH codes AS
    (
        SELECT c.Mdc
          , c.Seq
          , t.CodeSource
          , TRIM(s.value) AS Code
        FROM drg.FlowRuleCondition AS c
        JOIN drg.ConditionType AS t ON t.ConditionType = c.ConditionType
        CROSS APPLY STRING_SPLIT(c.Codes, '|') AS s
        WHERE c.ID_RuleVersion = @ID_RuleVersion
            AND t.CodeSource IS NOT NULL
    )
    , missing AS
    (
        SELECT CONCAT(x.Mdc, '/', x.Seq, ' ', x.Code, ' (', x.CodeSource, ')') AS Item
        FROM codes AS x
        WHERE (x.CodeSource = 'DxPdc' AND NOT EXISTS (SELECT 1 FROM drg.DiagnosisPdc AS d WHERE d.ID_RuleVersion = @ID_RuleVersion AND d.Pdc = x.Code))
            OR (x.CodeSource = 'DxAx' AND NOT EXISTS (SELECT 1 FROM drg.DiagnosisAx AS d WHERE d.ID_RuleVersion = @ID_RuleVersion AND d.Ax = x.Code))
            OR (x.CodeSource = 'ProcPdc' AND NOT EXISTS (SELECT 1 FROM drg.ProcedurePdc AS p WHERE p.ID_RuleVersion = @ID_RuleVersion AND p.Pdc = x.Code))
            OR (x.CodeSource = 'ProcAx' AND NOT EXISTS (SELECT 1 FROM drg.ProcedureAx AS p WHERE p.ID_RuleVersion = @ID_RuleVersion AND p.Ax = x.Code))
    )
    INSERT INTO @Result SELECT 'FlowRule_CodeNotInAnnex', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(Item AS NVARCHAR(MAX)), ', '), ''), 1000)
    FROM missing

    ;WITH bad AS
    (
        SELECT CONCAT(r.Mdc, '/', r.Seq, ' ', r.ResultType, ' ', r.Result) AS Item
        FROM drg.FlowRule AS r
        WHERE r.ID_RuleVersion = @ID_RuleVersion
            AND NOT (
                   (r.ResultType = 'DC' AND EXISTS (SELECT 1 FROM drg.Drg AS g WHERE g.ID_RuleVersion = @ID_RuleVersion AND g.Dc = r.Result AND g.Mdc = r.Mdc))
                OR (r.ResultType = 'DRG' AND EXISTS (SELECT 1 FROM drg.Drg AS g WHERE g.ID_RuleVersion = @ID_RuleVersion AND g.Drg = r.Result))
                OR (r.ResultType = 'Goto' AND EXISTS (SELECT 1 FROM drg.FlowRule AS s WHERE s.ID_RuleVersion = @ID_RuleVersion AND s.Mdc = r.Mdc AND s.Section = r.Result))
                OR (r.ResultType = 'Suffix' AND r.Section = 'Split' AND ISNULL(r.Result, '') IN ('0', '1', '2', '3', '4'))
                OR (r.ResultType IN ('Mdc', 'Outpatient') AND r.Mdc = '00' AND ISNULL(r.Result, '') LIKE '[0-9][0-9]')
                OR (r.ResultType IN ('PdxMdc', 'UnrelatedOr') AND r.Result IS NULL))
    )
    INSERT INTO @Result SELECT 'FlowRule_BadResult', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(Item AS NVARCHAR(MAX)), ', '), ''), 1000)
    FROM bad

    INSERT INTO @Result SELECT 'FlowRule_MdcWithoutRules', 'Error', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(m.Mdc AS VARCHAR(MAX)), ', '), ''), 1000)
    FROM (SELECT DISTINCT Mdc FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion AND Mdc <= '25') AS m
    WHERE NOT EXISTS (SELECT 1 FROM drg.FlowRule AS r WHERE r.ID_RuleVersion = @ID_RuleVersion AND r.Mdc = m.Mdc)

    -- reported, not blocking: same-day DCs (0620, 0622, 0625) cannot occur with the 24 h minimum stay
    ;WITH reached AS
    (
        SELECT Result AS Dc FROM drg.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion AND ResultType = 'DC'
        UNION
        SELECT LEFT(Result, 4) FROM drg.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion AND ResultType = 'DRG'
    )
    INSERT INTO @Result SELECT 'FlowRule_DcNotReached', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(d.Dc AS VARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY d.Dc), ''), 1000)
    FROM (SELECT DISTINCT Dc FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion AND Mdc <= '25' AND Dc NOT LIKE '26%') AS d
    WHERE NOT EXISTS (SELECT 1 FROM reached AS x WHERE x.Dc = d.Dc)

    -- reported, not blocking: PDCs reached through an Else row (22C, 25A) are not named in any rule
    ;WITH used AS
    (
        SELECT DISTINCT TRIM(s.value) AS Pdc
        FROM drg.FlowRuleCondition AS c
        CROSS APPLY STRING_SPLIT(c.Codes, '|') AS s
        WHERE c.ID_RuleVersion = @ID_RuleVersion
            AND c.ConditionType IN ('PdxPdc', 'DxPdc')
    )
    INSERT INTO @Result SELECT 'FlowRule_DxPdcNotNamed', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(p.Pdc AS VARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY p.Pdc), ''), 1000)
    FROM (SELECT DISTINCT Pdc FROM drg.DiagnosisPdc WHERE ID_RuleVersion = @ID_RuleVersion) AS p
    WHERE NOT EXISTS (SELECT 1 FROM used AS u WHERE u.Pdc = p.Pdc)

    -- reported, not blocking: rules that need a table PhilHealth does not publish (grouper warns on them)
    INSERT INTO @Result SELECT 'FlowRule_Open', 'Warning', COUNT(*)
      , LEFT(ISNULL(STRING_AGG(CAST(CONCAT(Mdc, '/', Seq) AS VARCHAR(MAX)), ', ') WITHIN GROUP (ORDER BY Mdc, Seq), ''), 1000)
    FROM drg.FlowRule
    WHERE ID_RuleVersion = @ID_RuleVersion
        AND IsOpen = 1

    DELETE FROM test.CheckResult
    WHERE ID_RuleVersion = @ID_RuleVersion

    INSERT INTO test.CheckResult (ID_RuleVersion, CheckName, Severity, FailedRows, Detail)
    SELECT @ID_RuleVersion, CheckName, Severity, FailedRows, Detail
    FROM @Result

    SELECT CheckName
      , Severity
      , FailedRows
      , Detail
    FROM @Result
    ORDER BY CASE WHEN FailedRows > 0 AND Severity = 'Error' THEN 0 WHEN FailedRows > 0 THEN 1 ELSE 2 END
      , CheckName
END
GO
