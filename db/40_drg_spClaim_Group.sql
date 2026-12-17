--=====================================================================================================
--                                       drg fnCondition_Compare
--=====================================================================================================
-- Purpose:  One comparison for every number condition of the flowcharts (LosDays>=21, Age>54, counts).
--           A missing value never meets a condition.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the function.
--=====================================================================================================
CREATE OR ALTER FUNCTION drg.fnCondition_Compare (
    @Value              INT
  , @Operator           VARCHAR(2)
  , @Number             INT
)
RETURNS INT
AS BEGIN
    RETURN CASE
        WHEN @Value IS NULL OR @Number IS NULL THEN 0
        WHEN @Operator = '<' AND @Value < @Number THEN 1
        WHEN @Operator = '<=' AND @Value <= @Number THEN 1
        WHEN @Operator = '>' AND @Value > @Number THEN 1
        WHEN @Operator = '>=' AND @Value >= @Number THEN 1
        WHEN @Operator = '=' AND @Value = @Number THEN 1
        ELSE 0
    END
END
GO

--=====================================================================================================
--                                          drg spClaim_Group
--=====================================================================================================
-- Purpose:  Groups claims into PhilHealth DRGs. One claim (JSON object) or a batch (JSON array, up to
--           1,000). JSON is only the way in: it is parsed once into typed temp tables and never stored.
--           Steps (manual section 3):
--             1 parse        typed columns, bad values become error codes, other claims go on
--             2 version      Active rule version in force on the discharge date
--             3 validation   errors 401-418 (lowest wins, ungroupable DRG), warnings 501-508 (the
--                            code is dropped), extension codes, dagger-asterisk substitution
--             4 facts        every PDC / AX / MDC the claim's codes belong to, one row each
--             5 flowcharts   one matching step used for every stage (Pre-MDC, MDC, MDC 14 sections,
--                            Split): a rule fires when all its conditions are met, lowest Seq wins
--             6 severity     CCL per SDx, recursive exclusion, PCCL (Annex C1-C5), or Split suffix
--             7 DRG          DC + last digit (manual Figure 13)
--           Rules that need a table PhilHealth does not publish are never guessed: NeedsReview.
--           Returns 4 result sets: claim result, rule path, CC levels, messages.
--
--           Claim JSON:
--             { "claimKey": "any id, returned as is", "sex": "M", "dateOfBirth": "1957-03-02",
--               "timeOfBirth": "08:30" (newborns), "admissionDateTime": "2026-10-01T08:00:00",
--               "dischargeDateTime": "2026-10-11T08:00:00", "disposition": "IMPROVED",
--               "admissionWeightKg": 3.1 (newborns), "pdx": "J18.9", "sdx": ["I10", "I50.0"],
--               "procedures": [ { "code": "66987", "laterality": "R" }, { "code": "11041+31" },
--                               { "code": "96.71" } ] }
--             disposition: IMPROVED, RECOVERED, HAMA, ABSCONDED, TRANSFERRED, EXPIRED.
--             procedure code: RVS (with +sites/sequence extension), or ICD-9-CM with a dot (manual 2.3).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE drg.spClaim_Group
    @ClaimJson          NVARCHAR(MAX)
AS BEGIN
    SET NOCOUNT ON
    SET XACT_ABORT ON

    DECLARE @Claims NVARCHAR(MAX) = LTRIM(@ClaimJson)
    DECLARE @StepNo INT = 0
    DECLARE @RankNo INT = 1
    DECLARE @MaxRankNo INT

    IF ISJSON(@Claims) = 0 OR @Claims IS NULL BEGIN
        ;THROW 50001, N'ClaimJson is not valid JSON', 1
    END
    IF LEFT(@Claims, 1) = N'{' SET @Claims = N'[' + @Claims + N']'
    IF (SELECT COUNT(*) FROM OPENJSON(@Claims)) > 1000 BEGIN
        ;THROW 50002, N'More than 1,000 claims in one call', 1
    END

    CREATE TABLE #Claim (
        ClaimNo             INT                             NOT NULL    PRIMARY KEY
      , IsObject            BIT                             NOT NULL
      , ClaimKey            NVARCHAR(50)                    NULL
      , Sex                 CHAR(1)                         NULL
      , DateOfBirth         DATE                            NULL
      , TimeOfBirth         TIME(0)                         NULL
      , AdmissionTime       DATETIME2(0)                    NULL
      , DischargeTime       DATETIME2(0)                    NULL
      , DischType           CHAR(1)                         NULL
      , AdmWtG              INT                             NULL
      , PdxOriginal         VARCHAR(10)                     NULL
      , Pdx                 VARCHAR(10)                     NULL
      , Age                 INT                             NULL
      , AgeDays             INT                             NULL
      , LosHours            INT                             NULL
      , LosDays             INT                             NULL
      , ID_RuleVersion      INT                             NULL
      , ErrorCode           SMALLINT                        NULL
      , PdxMdc              CHAR(2)                         NULL
      , AnyOrProc           BIT                             NOT NULL    DEFAULT (0)
      , PdxTrauma           BIT                             NOT NULL    DEFAULT (0)
      , DxTraumaSites       INT                             NOT NULL    DEFAULT (0)
      , UnacceptableOb      BIT                             NOT NULL    DEFAULT (0)
      , Mdc                 CHAR(2)                         NULL
      , Pdc                 VARCHAR(6)                      NULL
      , Dc                  CHAR(4)                         NULL
      , Pccl                TINYINT                         NULL
      , Drg                 CHAR(5)                         NULL
      , IsDone              BIT                             NOT NULL    DEFAULT (0)
    )
    CREATE TABLE #Diagnosis (
        ClaimNo             INT                             NOT NULL
      , Seq                 INT                             NOT NULL
      , Code                VARCHAR(10)                     NULL
      , DropCode            SMALLINT                        NULL
      , UsedForDc           BIT                             NOT NULL    DEFAULT (0)
      , PRIMARY KEY (ClaimNo, Seq)
    )
    CREATE TABLE #Procedure (
        ClaimNo             INT                             NOT NULL
      , Seq                 INT                             NOT NULL
      , CodeText            VARCHAR(30)                     NULL
      , BaseCode            VARCHAR(10)                     NULL
      , Laterality          VARCHAR(5)                      NULL
      , Sites               TINYINT                         NOT NULL
      , InstanceSeq         TINYINT                         NOT NULL
      , IsIcd9              BIT                             NOT NULL
      , ExtensionDefaulted  BIT                             NOT NULL
      , DropCode            SMALLINT                        NULL
      , PRIMARY KEY (ClaimNo, Seq)
    )
    CREATE TABLE #ProcIcd9 (
        ClaimNo             INT                             NOT NULL
      , ItemCode            VARCHAR(12)                     NOT NULL
      , Icd9                VARCHAR(10)                     NOT NULL
      , PRIMARY KEY (ClaimNo, Icd9, ItemCode)
    )
    CREATE TABLE #Fact (
        ClaimNo             INT                             NOT NULL
      , FactType            VARCHAR(10)                     NOT NULL
      , Code                VARCHAR(10)                     NOT NULL
      , Mdc                 VARCHAR(2)                      NOT NULL
      , ItemKind            CHAR(1)                         NOT NULL
      , ItemCode            VARCHAR(12)                     NOT NULL
    )
    CREATE CLUSTERED INDEX IX_Fact ON #Fact (ClaimNo, FactType, Code)
    CREATE TABLE #Stage (
        ClaimNo             INT                             NOT NULL    PRIMARY KEY
      , Mdc                 CHAR(2)                         NOT NULL
      , SectionGroup        VARCHAR(20)                     NOT NULL
    )
    CREATE TABLE #NextStage (
        ClaimNo             INT                             NOT NULL    PRIMARY KEY
      , Mdc                 CHAR(2)                         NOT NULL
      , SectionGroup        VARCHAR(20)                     NOT NULL
    )
    CREATE TABLE #ConditionResult (
        ClaimNo             INT                             NOT NULL
      , Mdc                 CHAR(2)                         NOT NULL
      , Seq                 INT                             NOT NULL
      , CondNo              TINYINT                         NOT NULL
      , IsMet               INT                             NULL
    )
    CREATE TABLE #Candidate (
        ClaimNo             INT                             NOT NULL
      , Mdc                 CHAR(2)                         NOT NULL
      , Seq                 INT                             NOT NULL
      , TotalConditions     INT                             NOT NULL
      , MetConditions       INT                             NOT NULL
      , UnknownConditions   INT                             NOT NULL
    )
    CREATE TABLE #Winner (
        ClaimNo             INT                             NOT NULL    PRIMARY KEY
      , Mdc                 CHAR(2)                         NOT NULL
      , Seq                 INT                             NOT NULL
      , Section             VARCHAR(20)                     NOT NULL
      , ResultType          VARCHAR(20)                     NOT NULL
      , Result              VARCHAR(10)                     NULL
    )
    CREATE TABLE #RulePath (
        ClaimNo             INT                             NOT NULL
      , StepNo              INT                             NOT NULL
      , Mdc                 CHAR(2)                         NOT NULL
      , Seq                 INT                             NOT NULL
      , Section             VARCHAR(20)                     NOT NULL
      , ResultType          VARCHAR(20)                     NOT NULL
      , Result              VARCHAR(10)                     NULL
      , PRIMARY KEY (ClaimNo, StepNo)
    )
    CREATE TABLE #Cc (
        ClaimNo             INT                             NOT NULL
      , Code                VARCHAR(10)                     NOT NULL
      , Ccl                 TINYINT                         NOT NULL
      , RankNo              INT                             NULL
      , PositionNo          INT                             NULL
      , IsKept              BIT                             NOT NULL
      , PRIMARY KEY (ClaimNo, Code)
    )
    CREATE TABLE #Message (
        ClaimNo             INT                             NOT NULL
      , Code                SMALLINT                        NOT NULL
      , Detail              NVARCHAR(200)                   NULL
    )

    ---------------------------------------------------------------------------------------- 1 parse
    INSERT INTO #Claim (ClaimNo, IsObject, ClaimKey, Sex, DateOfBirth, TimeOfBirth, AdmissionTime, DischargeTime
        , DischType, AdmWtG, PdxOriginal)
    SELECT CAST(claim_item.[key] AS INT) + 1
      , CASE WHEN claim_item.type = 5 THEN 1 ELSE 0 END
      , claim_field.claimKey
      , CASE UPPER(TRIM(claim_field.sex)) WHEN 'M' THEN 'M' WHEN 'F' THEN 'F' END
      , TRY_CONVERT(DATE, claim_field.dateOfBirth)
      , TRY_CONVERT(TIME(0), claim_field.timeOfBirth)
      , TRY_CONVERT(DATETIME2(0), claim_field.admissionDateTime)
      , TRY_CONVERT(DATETIME2(0), claim_field.dischargeDateTime)
      , discharge_type.DischType
      , CAST(ROUND(TRY_CAST(claim_field.admissionWeightKg AS DECIMAL(9, 3)) * 1000, 0) AS INT)
      , NULLIF(UPPER(REPLACE(TRIM(claim_field.pdx), '.', '')), '')
    FROM OPENJSON(@Claims) AS claim_item
    OUTER APPLY OPENJSON(CASE WHEN claim_item.type = 5 THEN claim_item.value END)
        WITH (
            claimKey            NVARCHAR(50)    '$.claimKey'
          , sex                 NVARCHAR(10)    '$.sex'
          , dateOfBirth         NVARCHAR(30)    '$.dateOfBirth'
          , timeOfBirth         NVARCHAR(10)    '$.timeOfBirth'
          , admissionDateTime   NVARCHAR(30)    '$.admissionDateTime'
          , dischargeDateTime   NVARCHAR(30)    '$.dischargeDateTime'
          , disposition         NVARCHAR(20)    '$.disposition'
          , admissionWeightKg   NVARCHAR(20)    '$.admissionWeightKg'
          , pdx                 NVARCHAR(20)    '$.pdx'
        ) AS claim_field
    LEFT JOIN drg.DischargeType AS discharge_type ON discharge_type.Disposition = UPPER(TRIM(claim_field.disposition))

    INSERT INTO #Diagnosis (ClaimNo, Seq, Code)
    SELECT CAST(claim_item.[key] AS INT) + 1
      , CAST(sdx_item.[key] AS INT) + 1
      , NULLIF(UPPER(REPLACE(TRIM(CASE WHEN sdx_item.type = 1 THEN sdx_item.value END), '.', '')), '')
    FROM OPENJSON(@Claims) AS claim_item
    CROSS APPLY OPENJSON(CASE WHEN claim_item.type = 5 THEN claim_item.value END, '$.sdx') AS sdx_item

    ;WITH parsed_code AS
    (
        SELECT CAST(claim_item.[key] AS INT) + 1 AS ClaimNo
          , CAST(procedure_item.[key] AS INT) + 1 AS Seq
          , UPPER(TRIM(procedure_field.code)) AS CodeText
          , NULLIF(UPPER(TRIM(procedure_field.laterality)), '') AS Laterality
        FROM OPENJSON(@Claims) AS claim_item
        CROSS APPLY OPENJSON(CASE WHEN claim_item.type = 5 THEN claim_item.value END, '$.procedures') AS procedure_item
        OUTER APPLY OPENJSON(CASE WHEN procedure_item.type = 5 THEN procedure_item.value END)
            WITH (
                code                NVARCHAR(30)    '$.code'
              , laterality          NVARCHAR(5)     '$.laterality'
            ) AS procedure_field
    )
    , split_code AS
    (
        SELECT ClaimNo
          , Seq
          , CodeText
          , Laterality
          , CASE WHEN CHARINDEX('+', CodeText) > 0 THEN LEFT(CodeText, CHARINDEX('+', CodeText) - 1) ELSE CodeText END AS MainCode
          , CASE WHEN CHARINDEX('+', CodeText) > 0 THEN SUBSTRING(CodeText, CHARINDEX('+', CodeText) + 1, 10) END AS Extension
        FROM parsed_code
    )
    INSERT INTO #Procedure (ClaimNo, Seq, CodeText, BaseCode, Laterality, Sites, InstanceSeq, IsIcd9, ExtensionDefaulted)
    SELECT ClaimNo
      , Seq
      , LEFT(CodeText, 30)
      , NULLIF(LEFT(REPLACE(MainCode, '.', ''), 10), '')
      , Laterality
      , CASE WHEN Extension LIKE '[1-9][1-9]' THEN CAST(LEFT(Extension, 1) AS TINYINT) ELSE 1 END
      , CASE WHEN Extension LIKE '[1-9][1-9]' THEN CAST(RIGHT(Extension, 1) AS TINYINT) ELSE 1 END
      , CASE WHEN MainCode LIKE '%.%' THEN 1 ELSE 0 END
      , CASE WHEN Extension IS NOT NULL AND Extension NOT LIKE '[1-9][1-9]' THEN 1 ELSE 0 END
    FROM split_code

    -- sequence digits must run 1, 2, 3 for a code, otherwise the code counts once (manual 2.2.1 3.b)
    ;WITH broken_sequence AS
    (
        SELECT ClaimNo
          , BaseCode
        FROM #Procedure
        WHERE BaseCode IS NOT NULL
        GROUP BY ClaimNo, BaseCode
        HAVING MIN(InstanceSeq) <> 1
            OR MAX(InstanceSeq) <> COUNT(DISTINCT InstanceSeq)
    )
    UPDATE procedure_row
    SET InstanceSeq = 1
      , Sites = 1
      , ExtensionDefaulted = 1
    FROM #Procedure AS procedure_row
    JOIN broken_sequence ON broken_sequence.ClaimNo = procedure_row.ClaimNo
        AND broken_sequence.BaseCode = procedure_row.BaseCode

    ---------------------------------------------------------------------------------------- 2 version
    UPDATE claim
    SET ID_RuleVersion = version_pick.ID
    FROM #Claim AS claim
    OUTER APPLY (
        SELECT TOP (1) rule_version.ID
        FROM pipeline.RuleVersion AS rule_version
        WHERE rule_version.Status = 'Active'
            AND rule_version.EffectiveFrom <= COALESCE(CAST(claim.DischargeTime AS DATE), CAST(SYSUTCDATETIME() AS DATE))
        ORDER BY rule_version.EffectiveFrom DESC, rule_version.ID DESC
    ) AS version_pick

    ---------------------------------------------------------------------------------------- 3 validation
    UPDATE #Claim
    SET Age = DATEDIFF(YEAR, DateOfBirth, CAST(AdmissionTime AS DATE))
            - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, DateOfBirth, CAST(AdmissionTime AS DATE)), DateOfBirth) > CAST(AdmissionTime AS DATE) THEN 1 ELSE 0 END
      , AgeDays = DATEDIFF(MINUTE
            , DATEADD(MINUTE, DATEDIFF(MINUTE, CAST('00:00' AS TIME(0)), ISNULL(TimeOfBirth, CAST('00:00' AS TIME(0)))), CAST(DateOfBirth AS DATETIME2(0)))
            , AdmissionTime) / 1440
    WHERE DateOfBirth IS NOT NULL
        AND AdmissionTime IS NOT NULL

    -- LOS days = date difference, plus a day when the discharge time is more than 6 hours after the admission time
    UPDATE #Claim
    SET LosHours = DATEDIFF(MINUTE, AdmissionTime, DischargeTime) / 60
      , LosDays = DATEDIFF(DAY, AdmissionTime, DischargeTime)
            + CASE WHEN CAST(DischargeTime AS TIME(0)) > CAST(AdmissionTime AS TIME(0))
                        AND DATEDIFF(MINUTE, CAST(AdmissionTime AS TIME(0)), CAST(DischargeTime AS TIME(0))) > 360 THEN 1 ELSE 0 END
    WHERE AdmissionTime IS NOT NULL
        AND DischargeTime IS NOT NULL

    UPDATE claim
    SET ErrorCode = CASE
            WHEN claim.IsObject = 0 THEN 911
            WHEN claim.ID_RuleVersion IS NULL THEN 909
            ELSE error_pick.Code
        END
    FROM #Claim AS claim
    OUTER APPLY (
        SELECT COUNT(*) AS CodeRows
          , ISNULL(SUM(diagnosis_fit.IsAcceptable), 0) AS AcceptableRows
          , ISNULL(SUM(diagnosis_fit.IsAgeFit), 0) AS AgeFitRows
          , ISNULL(SUM(diagnosis_fit.IsSexFit), 0) AS SexFitRows
        FROM (
            SELECT CASE WHEN diagnosis.AcceptablePdx = 1 THEN 1 ELSE 0 END AS IsAcceptable
              , CASE WHEN (diagnosis.MinAge IS NULL OR claim.Age >= diagnosis.MinAge)
                        AND (diagnosis.MaxAge IS NULL OR claim.Age <= diagnosis.MaxAge)
                        AND (ISNULL(diagnosis.MinAgeDays, 0) = 0 OR claim.AgeDays >= diagnosis.MinAgeDays) THEN 1 ELSE 0 END AS IsAgeFit
              , CASE WHEN diagnosis.Sex IS NULL OR diagnosis.Sex = claim.Sex THEN 1 ELSE 0 END AS IsSexFit
            FROM drg.Diagnosis AS diagnosis
            WHERE diagnosis.ID_RuleVersion = claim.ID_RuleVersion
                AND diagnosis.Icd10 = claim.PdxOriginal
        ) AS diagnosis_fit
    ) AS pdx_check
    OUTER APPLY (
        SELECT MIN(error_check.Code) AS Code
        FROM (VALUES
            (401, CASE WHEN claim.PdxOriginal IS NULL THEN 1 ELSE 0 END)
          , (402, CASE WHEN claim.Sex IS NULL THEN 1 ELSE 0 END)
          , (403, CASE WHEN claim.DateOfBirth IS NULL THEN 1 ELSE 0 END)
          , (404, CASE WHEN claim.AdmissionTime IS NULL THEN 1 ELSE 0 END)
          , (406, CASE WHEN claim.DischargeTime IS NULL THEN 1 ELSE 0 END)
          , (408, CASE WHEN claim.DischType IS NULL THEN 1 ELSE 0 END)
          , (409, CASE WHEN claim.AgeDays < 28 AND claim.AdmWtG IS NULL THEN 1 ELSE 0 END)
          , (411, CASE WHEN claim.PdxOriginal IS NOT NULL AND pdx_check.CodeRows = 0 THEN 1 ELSE 0 END)
          , (412, CASE WHEN claim.PdxOriginal LIKE '[VWXY]%' THEN 1 ELSE 0 END)
          , (413, CASE WHEN pdx_check.CodeRows > 0 AND pdx_check.AcceptableRows = 0 THEN 1 ELSE 0 END)
          , (414, CASE WHEN pdx_check.CodeRows > 0 AND claim.Age IS NOT NULL AND pdx_check.AgeFitRows = 0 THEN 1 ELSE 0 END)
          , (415, CASE WHEN pdx_check.CodeRows > 0 AND claim.Sex IS NOT NULL AND pdx_check.SexFitRows = 0 THEN 1 ELSE 0 END)
          , (416, CASE WHEN claim.Age < 0 OR claim.Age > 124 THEN 1 ELSE 0 END)
          , (417, CASE WHEN claim.DischargeTime < claim.AdmissionTime THEN 1 ELSE 0 END)
          , (418, CASE WHEN claim.AgeDays < 28 AND claim.AdmWtG < 300 THEN 1 ELSE 0 END)
        ) AS error_check (Code, IsFailed)
        WHERE error_check.IsFailed = 1
    ) AS error_pick

    UPDATE claim
    SET Drg = grouper_message.Drg
      , Mdc = '26'
      , IsDone = 1
    FROM #Claim AS claim
    JOIN drg.GrouperMessage AS grouper_message ON grouper_message.Code = claim.ErrorCode

    -- SDx warnings: the code is left out of grouping
    UPDATE diagnosis_row
    SET DropCode = warning_pick.Code
    FROM #Diagnosis AS diagnosis_row
    JOIN #Claim AS claim ON claim.ClaimNo = diagnosis_row.ClaimNo
    OUTER APPLY (
        SELECT COUNT(*) AS CodeRows
          , ISNULL(SUM(diagnosis_fit.IsAgeFit), 0) AS AgeFitRows
          , ISNULL(SUM(diagnosis_fit.IsSexFit), 0) AS SexFitRows
        FROM (
            SELECT CASE WHEN (diagnosis.MinAge IS NULL OR claim.Age >= diagnosis.MinAge)
                        AND (diagnosis.MaxAge IS NULL OR claim.Age <= diagnosis.MaxAge)
                        AND (ISNULL(diagnosis.MinAgeDays, 0) = 0 OR claim.AgeDays >= diagnosis.MinAgeDays) THEN 1 ELSE 0 END AS IsAgeFit
              , CASE WHEN diagnosis.Sex IS NULL OR diagnosis.Sex = claim.Sex THEN 1 ELSE 0 END AS IsSexFit
            FROM drg.Diagnosis AS diagnosis
            WHERE diagnosis.ID_RuleVersion = claim.ID_RuleVersion
                AND diagnosis.Icd10 = diagnosis_row.Code
        ) AS diagnosis_fit
    ) AS sdx_check
    CROSS APPLY (
        SELECT MIN(warning_check.Code) AS Code
        FROM (VALUES
            (501, CASE WHEN diagnosis_row.Code IS NULL OR sdx_check.CodeRows = 0 THEN 1 ELSE 0 END)
          , (502, CASE WHEN diagnosis_row.Code = claim.PdxOriginal THEN 1 ELSE 0 END)
          , (503, CASE WHEN EXISTS (SELECT 1
                                    FROM #Diagnosis AS earlier_diagnosis
                                    WHERE earlier_diagnosis.ClaimNo = diagnosis_row.ClaimNo
                                        AND earlier_diagnosis.Code = diagnosis_row.Code
                                        AND earlier_diagnosis.Seq < diagnosis_row.Seq) THEN 1 ELSE 0 END)
          , (504, CASE WHEN sdx_check.CodeRows > 0 AND sdx_check.AgeFitRows = 0 THEN 1 ELSE 0 END)
          , (505, CASE WHEN sdx_check.CodeRows > 0 AND sdx_check.SexFitRows = 0 THEN 1 ELSE 0 END)
        ) AS warning_check (Code, IsFailed)
        WHERE warning_check.IsFailed = 1
    ) AS warning_pick
    WHERE claim.IsDone = 0

    -- procedure warnings
    UPDATE procedure_row
    SET DropCode = warning_pick.Code
    FROM #Procedure AS procedure_row
    JOIN #Claim AS claim ON claim.ClaimNo = procedure_row.ClaimNo
    CROSS APPLY (
        SELECT MIN(warning_check.Code) AS Code
        FROM (VALUES
            (506, CASE
                    WHEN procedure_row.BaseCode IS NULL THEN 1
                    WHEN procedure_row.IsIcd9 = 0 AND NOT EXISTS (SELECT 1
                                                                  FROM drg.ProcedureMap AS procedure_map
                                                                  WHERE procedure_map.ID_RuleVersion = claim.ID_RuleVersion
                                                                      AND procedure_map.RvsCode = procedure_row.BaseCode) THEN 1
                    WHEN procedure_row.IsIcd9 = 1 AND NOT EXISTS (SELECT 1
                                                                  FROM drg.ProcedurePdc AS procedure_pdc
                                                                  WHERE procedure_pdc.ID_RuleVersion = claim.ID_RuleVersion
                                                                      AND procedure_pdc.Icd9 = procedure_row.BaseCode)
                                                  AND NOT EXISTS (SELECT 1
                                                                  FROM drg.ProcedureAx AS procedure_ax
                                                                  WHERE procedure_ax.ID_RuleVersion = claim.ID_RuleVersion
                                                                      AND procedure_ax.Icd9 = procedure_row.BaseCode)
                                                  AND NOT EXISTS (SELECT 1
                                                                  FROM drg.ProcedureMap AS procedure_map
                                                                  WHERE procedure_map.ID_RuleVersion = claim.ID_RuleVersion
                                                                      AND procedure_map.Icd9 = procedure_row.BaseCode) THEN 1
                    ELSE 0
                END)
          , (507, CASE WHEN EXISTS (SELECT 1
                                    FROM #Procedure AS earlier_procedure
                                    WHERE earlier_procedure.ClaimNo = procedure_row.ClaimNo
                                        AND earlier_procedure.BaseCode = procedure_row.BaseCode
                                        AND ISNULL(earlier_procedure.Laterality, '') = ISNULL(procedure_row.Laterality, '')
                                        AND earlier_procedure.InstanceSeq = procedure_row.InstanceSeq
                                        AND earlier_procedure.Seq < procedure_row.Seq) THEN 1 ELSE 0 END)
          , (508, CASE WHEN procedure_row.IsIcd9 = 0 AND EXISTS (SELECT 1
                                                                 FROM drg.ProcedureMap AS procedure_map
                                                                 WHERE procedure_map.ID_RuleVersion = claim.ID_RuleVersion
                                                                     AND procedure_map.RvsCode = procedure_row.BaseCode
                                                                     AND procedure_map.ValidSex IS NOT NULL
                                                                     AND procedure_map.ValidSex <> claim.Sex) THEN 1 ELSE 0 END)
        ) AS warning_check (Code, IsFailed)
        WHERE warning_check.IsFailed = 1
    ) AS warning_pick
    WHERE claim.IsDone = 0

    -- dagger-asterisk: the first SDx that is the asterisk of the PDx becomes the PDx (manual 3.1.3)
    UPDATE #Claim
    SET Pdx = PdxOriginal
    WHERE IsDone = 0

    ;WITH swap_candidate AS
    (
        SELECT diagnosis_row.ClaimNo
          , diagnosis_row.Seq
          , diagnosis_row.Code AS Asterisk
          , claim.PdxOriginal AS Dagger
          , ROW_NUMBER() OVER (PARTITION BY diagnosis_row.ClaimNo ORDER BY diagnosis_row.Seq) AS PickNo
        FROM #Diagnosis AS diagnosis_row
        JOIN #Claim AS claim ON claim.ClaimNo = diagnosis_row.ClaimNo
        JOIN drg.DaggerAsterisk AS dagger_asterisk ON dagger_asterisk.ID_RuleVersion = claim.ID_RuleVersion
            AND dagger_asterisk.Dagger = claim.PdxOriginal
            AND dagger_asterisk.Asterisk = diagnosis_row.Code
        WHERE claim.IsDone = 0
            AND diagnosis_row.DropCode IS NULL
    )
    SELECT ClaimNo
      , Seq
      , Asterisk
      , Dagger
    INTO #Swap
    FROM swap_candidate
    WHERE PickNo = 1

    UPDATE claim
    SET Pdx = swap.Asterisk
    FROM #Claim AS claim
    JOIN #Swap AS swap ON swap.ClaimNo = claim.ClaimNo

    UPDATE diagnosis_row
    SET Code = swap.Dagger
    FROM #Diagnosis AS diagnosis_row
    JOIN #Swap AS swap ON swap.ClaimNo = diagnosis_row.ClaimNo
        AND swap.Seq = diagnosis_row.Seq

    -- MDC of the PDx: rows for this sex; codes in two MDCs (e.g. 12 male / 13 female) resolve by sex
    UPDATE claim
    SET PdxMdc = COALESCE(sex_fit.Mdc, any_sex.Mdc)
    FROM #Claim AS claim
    OUTER APPLY (
        SELECT MIN(diagnosis.Mdc) AS Mdc
          , COUNT(*) AS MdcCount
        FROM drg.Diagnosis AS diagnosis
        WHERE diagnosis.ID_RuleVersion = claim.ID_RuleVersion
            AND diagnosis.Icd10 = claim.Pdx
            AND (diagnosis.Sex IS NULL OR diagnosis.Sex = claim.Sex)
    ) AS sex_fit
    OUTER APPLY (
        SELECT MIN(diagnosis.Mdc) AS Mdc
        FROM drg.Diagnosis AS diagnosis
        WHERE diagnosis.ID_RuleVersion = claim.ID_RuleVersion
            AND diagnosis.Icd10 = claim.Pdx
    ) AS any_sex
    WHERE claim.IsDone = 0

    INSERT INTO #Message (ClaimNo, Code, Detail)
    SELECT claim.ClaimNo
      , 904
      , CONCAT(claim.Pdx, N' is in MDC ', STRING_AGG(diagnosis.Mdc, ', ') WITHIN GROUP (ORDER BY diagnosis.Mdc))
    FROM #Claim AS claim
    JOIN drg.Diagnosis AS diagnosis ON diagnosis.ID_RuleVersion = claim.ID_RuleVersion
        AND diagnosis.Icd10 = claim.Pdx
        AND (diagnosis.Sex IS NULL OR diagnosis.Sex = claim.Sex)
    WHERE claim.IsDone = 0
    GROUP BY claim.ClaimNo, claim.Pdx
    HAVING COUNT(*) > 1

    ---------------------------------------------------------------------------------------- 4 facts
    -- each procedure instance as ICD-9 codes; a code done more than once also counts as 'code>1' (Annex B1, B3)
    INSERT INTO #ProcIcd9 (ClaimNo, ItemCode, Icd9)
    SELECT DISTINCT procedure_row.ClaimNo
      , CAST(procedure_row.Seq AS VARCHAR(12))
      , procedure_map.Icd9
    FROM #Procedure AS procedure_row
    JOIN #Claim AS claim ON claim.ClaimNo = procedure_row.ClaimNo
    JOIN drg.ProcedureMap AS procedure_map ON procedure_map.ID_RuleVersion = claim.ID_RuleVersion
        AND procedure_map.RvsCode = procedure_row.BaseCode
    WHERE claim.IsDone = 0
        AND procedure_row.DropCode IS NULL
        AND procedure_row.IsIcd9 = 0
    UNION
    SELECT procedure_row.ClaimNo
      , CAST(procedure_row.Seq AS VARCHAR(12))
      , procedure_row.BaseCode
    FROM #Procedure AS procedure_row
    JOIN #Claim AS claim ON claim.ClaimNo = procedure_row.ClaimNo
    WHERE claim.IsDone = 0
        AND procedure_row.DropCode IS NULL
        AND procedure_row.IsIcd9 = 1

    ;WITH counted AS
    (
        SELECT ClaimNo
          , ItemCode
          , Icd9
          , COUNT(*) OVER (PARTITION BY ClaimNo, Icd9) AS InstanceCount
        FROM #ProcIcd9
    )
    INSERT INTO #ProcIcd9 (ClaimNo, ItemCode, Icd9)
    SELECT ClaimNo
      , ItemCode
      , LEFT(Icd9 + '>1', 10)
    FROM counted
    WHERE InstanceCount > 1

    -- combination codes (Annex C COMBI): both codes done -> the combination code is a procedure too
    INSERT INTO #ProcIcd9 (ClaimNo, ItemCode, Icd9)
    SELECT claim.ClaimNo
      , 'C' + combination.CombiCode
      , combination.CombiCode
    FROM #Claim AS claim
    JOIN drg.Combination AS combination ON combination.ID_RuleVersion = claim.ID_RuleVersion
    WHERE claim.IsDone = 0
        AND EXISTS (SELECT 1 FROM #ProcIcd9 AS first_code WHERE first_code.ClaimNo = claim.ClaimNo AND first_code.Icd9 = combination.Code1)
        AND EXISTS (SELECT 1 FROM #ProcIcd9 AS second_code WHERE second_code.ClaimNo = claim.ClaimNo AND second_code.Icd9 = combination.Code2)

    ;WITH diagnosis_item AS
    (
        SELECT claim.ClaimNo
          , claim.ID_RuleVersion
          , 'P' AS ItemKind
          , claim.Pdx AS Code
        FROM #Claim AS claim
        WHERE claim.IsDone = 0
        UNION
        SELECT claim.ClaimNo
          , claim.ID_RuleVersion
          , 'S'
          , diagnosis_row.Code
        FROM #Diagnosis AS diagnosis_row
        JOIN #Claim AS claim ON claim.ClaimNo = diagnosis_row.ClaimNo
        WHERE claim.IsDone = 0
            AND diagnosis_row.DropCode IS NULL
    )
    INSERT INTO #Fact (ClaimNo, FactType, Code, Mdc, ItemKind, ItemCode)
    SELECT diagnosis_item.ClaimNo, 'DxPdc', diagnosis_pdc.Pdc, diagnosis_pdc.Mdc, diagnosis_item.ItemKind, diagnosis_item.Code
    FROM diagnosis_item
    JOIN drg.DiagnosisPdc AS diagnosis_pdc ON diagnosis_pdc.ID_RuleVersion = diagnosis_item.ID_RuleVersion
        AND diagnosis_pdc.Icd10 = diagnosis_item.Code
    UNION ALL
    SELECT diagnosis_item.ClaimNo, 'DxAx', diagnosis_ax.Ax, '', diagnosis_item.ItemKind, diagnosis_item.Code
    FROM diagnosis_item
    JOIN drg.DiagnosisAx AS diagnosis_ax ON diagnosis_ax.ID_RuleVersion = diagnosis_item.ID_RuleVersion
        AND diagnosis_ax.Icd10 = diagnosis_item.Code

    INSERT INTO #Fact (ClaimNo, FactType, Code, Mdc, ItemKind, ItemCode)
    SELECT proc_icd9.ClaimNo, 'ProcPdc', procedure_pdc.Pdc, procedure_pdc.Mdc, 'R', proc_icd9.ItemCode
    FROM #ProcIcd9 AS proc_icd9
    JOIN #Claim AS claim ON claim.ClaimNo = proc_icd9.ClaimNo
    JOIN drg.ProcedurePdc AS procedure_pdc ON procedure_pdc.ID_RuleVersion = claim.ID_RuleVersion
        AND procedure_pdc.Icd9 = proc_icd9.Icd9
    UNION ALL
    SELECT proc_icd9.ClaimNo, 'ProcAx', procedure_ax.Ax, '', 'R', proc_icd9.ItemCode
    FROM #ProcIcd9 AS proc_icd9
    JOIN #Claim AS claim ON claim.ClaimNo = proc_icd9.ClaimNo
    JOIN drg.ProcedureAx AS procedure_ax ON procedure_ax.ID_RuleVersion = claim.ID_RuleVersion
        AND procedure_ax.Icd9 = proc_icd9.Icd9
    UNION ALL
    SELECT ClaimNo, 'PdxMdc', PdxMdc, '', 'P', Pdx
    FROM #Claim
    WHERE IsDone = 0
        AND PdxMdc IS NOT NULL
    UNION ALL
    SELECT ClaimNo, 'DischType', DischType, '', 'C', ''
    FROM #Claim
    WHERE IsDone = 0

    ;WITH obstetric AS
    (
        SELECT claim.ClaimNo
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'DeliveryDx' THEN 1 ELSE 0 END) AS HasDeliveryDx
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'NoDeliveryPdx' AND claim_code.CodeKind = 'P' THEN 1 ELSE 0 END) AS HasNoDeliveryPdx
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'VaginalDx' THEN 1 ELSE 0 END) AS HasVaginalDx
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'CesareanDx' THEN 1 ELSE 0 END) AS HasCesareanDx
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'VaginalRvs' THEN 1 ELSE 0 END) AS HasVaginalRvs
          , MAX(CASE WHEN obstetric_code.CodeGroup = 'CesareanRvs' THEN 1 ELSE 0 END) AS HasCesareanRvs
        FROM #Claim AS claim
        CROSS APPLY (
            SELECT 'P' AS CodeKind, claim.Pdx AS Code
            UNION ALL
            SELECT 'S', diagnosis_row.Code
            FROM #Diagnosis AS diagnosis_row
            WHERE diagnosis_row.ClaimNo = claim.ClaimNo
                AND diagnosis_row.DropCode IS NULL
            UNION ALL
            SELECT 'R', procedure_row.BaseCode
            FROM #Procedure AS procedure_row
            WHERE procedure_row.ClaimNo = claim.ClaimNo
                AND procedure_row.DropCode IS NULL
                AND procedure_row.IsIcd9 = 0
        ) AS claim_code
        JOIN drg.ObstetricCode AS obstetric_code ON claim_code.Code BETWEEN obstetric_code.CodeFrom AND obstetric_code.CodeTo
            AND ((claim_code.CodeKind = 'R' AND obstetric_code.CodeGroup IN ('VaginalRvs', 'CesareanRvs'))
                OR (claim_code.CodeKind <> 'R' AND obstetric_code.CodeGroup NOT IN ('VaginalRvs', 'CesareanRvs')))
        WHERE claim.IsDone = 0
        GROUP BY claim.ClaimNo
    )
    UPDATE claim
    SET UnacceptableOb = CASE
            WHEN obstetric.HasDeliveryDx = 1 AND obstetric.HasNoDeliveryPdx = 1 THEN 1
            WHEN obstetric.HasVaginalRvs = 1 AND obstetric.HasVaginalDx = 0 THEN 1
            WHEN obstetric.HasCesareanRvs = 1 AND obstetric.HasCesareanDx = 0 THEN 1
            ELSE 0
        END
    FROM #Claim AS claim
    JOIN obstetric ON obstetric.ClaimNo = claim.ClaimNo

    -- OR procedure = hierarchy score above 0 in Annex B1 (manual 3.4); trauma sites from Annex B MDC 24
    UPDATE claim
    SET AnyOrProc = CASE WHEN EXISTS (SELECT 1
                                      FROM #ProcIcd9 AS proc_icd9
                                      JOIN drg.ProcedurePdc AS procedure_pdc ON procedure_pdc.ID_RuleVersion = claim.ID_RuleVersion
                                          AND procedure_pdc.Icd9 = proc_icd9.Icd9
                                      WHERE proc_icd9.ClaimNo = claim.ClaimNo
                                          AND procedure_pdc.HierarchyScore > 0) THEN 1 ELSE 0 END
      , PdxTrauma = CASE WHEN EXISTS (SELECT 1
                                      FROM drg.TraumaSite AS trauma_site
                                      WHERE trauma_site.ID_RuleVersion = claim.ID_RuleVersion
                                          AND trauma_site.Icd10 = claim.Pdx) THEN 1 ELSE 0 END
      , DxTraumaSites = (SELECT COUNT(DISTINCT trauma_site.Site)
                         FROM drg.TraumaSite AS trauma_site
                         WHERE trauma_site.ID_RuleVersion = claim.ID_RuleVersion
                             AND trauma_site.Site BETWEEN 1 AND 8
                             AND (trauma_site.Icd10 = claim.Pdx
                                 OR trauma_site.Icd10 IN (SELECT diagnosis_row.Code
                                                          FROM #Diagnosis AS diagnosis_row
                                                          WHERE diagnosis_row.ClaimNo = claim.ClaimNo
                                                              AND diagnosis_row.DropCode IS NULL)))
    FROM #Claim AS claim
    WHERE claim.IsDone = 0

    ---------------------------------------------------------------------------------------- 5 flowcharts
    INSERT INTO #Stage (ClaimNo, Mdc, SectionGroup)
    SELECT ClaimNo, '00', 'PreMdc'
    FROM #Claim
    WHERE IsDone = 0

    WHILE EXISTS (SELECT 1 FROM #Stage) AND @StepNo < 12 BEGIN
        SET @StepNo = @StepNo + 1
        TRUNCATE TABLE #ConditionResult
        TRUNCATE TABLE #Candidate
        TRUNCATE TABLE #Winner
        TRUNCATE TABLE #NextStage

        -- every condition of every rule in the claim's current stage: 1 met, 0 not met, NULL unknown (open)
        INSERT INTO #ConditionResult (ClaimNo, Mdc, Seq, CondNo, IsMet)
        SELECT stage.ClaimNo
          , flow_rule.Mdc
          , flow_rule.Seq
          , rule_condition.CondNo
          , CASE
                WHEN condition_type.SourceMissing = 1 THEN NULL
                WHEN condition_type.ArgKind = 'None' THEN
                    CASE rule_condition.ConditionType
                        WHEN 'Else' THEN 1
                        WHEN 'AnyOrProc' THEN CAST(claim.AnyOrProc AS INT)
                        WHEN 'NoAdmWt' THEN CASE WHEN claim.AdmWtG IS NULL THEN 1 ELSE 0 END
                        WHEN 'PdxTrauma' THEN CAST(claim.PdxTrauma AS INT)
                        WHEN 'UnacceptableObCombination' THEN CAST(claim.UnacceptableOb AS INT)
                        ELSE 0
                    END
                WHEN condition_type.ArgKind = 'Number' THEN
                    drg.fnCondition_Compare(
                        CASE rule_condition.ConditionType
                            WHEN 'LosHours' THEN claim.LosHours
                            WHEN 'LosDays' THEN claim.LosDays
                            WHEN 'Age' THEN claim.Age
                            WHEN 'AgeDays' THEN claim.AgeDays
                            WHEN 'AdmWtG' THEN claim.AdmWtG
                            WHEN 'DxTraumaSites' THEN claim.DxTraumaSites
                        END
                      , rule_condition.Operator
                      , rule_condition.Number)
                WHEN condition_type.ArgKind = 'Codes' THEN
                    CASE WHEN EXISTS (SELECT 1
                                      FROM drg.FlowRuleConditionCode AS condition_code
                                      JOIN #Fact AS fact ON fact.ClaimNo = claim.ClaimNo
                                          AND fact.FactType = condition_type.FactType
                                          AND fact.Code = condition_code.Code
                                      WHERE condition_code.ID_RuleVersion = rule_condition.ID_RuleVersion
                                          AND condition_code.Mdc = rule_condition.Mdc
                                          AND condition_code.Seq = rule_condition.Seq
                                          AND condition_code.CondNo = rule_condition.CondNo
                                          AND fact.Mdc IN ('', flow_rule.Mdc)
                                          AND (condition_type.ItemKind IS NULL OR fact.ItemKind = condition_type.ItemKind)) THEN 1 ELSE 0 END
                WHEN condition_type.ArgKind = 'CountCodes' THEN
                    drg.fnCondition_Compare(
                        (SELECT COUNT(DISTINCT fact.ItemKind + fact.ItemCode)
                         FROM drg.FlowRuleConditionCode AS condition_code
                         JOIN #Fact AS fact ON fact.ClaimNo = claim.ClaimNo
                             AND fact.FactType = condition_type.FactType
                             AND fact.Code = condition_code.Code
                         WHERE condition_code.ID_RuleVersion = rule_condition.ID_RuleVersion
                             AND condition_code.Mdc = rule_condition.Mdc
                             AND condition_code.Seq = rule_condition.Seq
                             AND condition_code.CondNo = rule_condition.CondNo
                             AND fact.Mdc IN ('', flow_rule.Mdc)
                             AND (condition_type.ItemKind IS NULL OR fact.ItemKind = condition_type.ItemKind))
                      , rule_condition.Operator
                      , rule_condition.Number)
            END
        FROM #Stage AS stage
        JOIN #Claim AS claim ON claim.ClaimNo = stage.ClaimNo
        JOIN drg.FlowRule AS flow_rule ON flow_rule.ID_RuleVersion = claim.ID_RuleVersion
            AND flow_rule.Mdc = stage.Mdc
            AND (flow_rule.Section = stage.SectionGroup
                OR (stage.SectionGroup = 'Main' AND flow_rule.Section IN ('Surgical', 'Medical')))
        JOIN drg.FlowRuleCondition AS rule_condition ON rule_condition.ID_RuleVersion = flow_rule.ID_RuleVersion
            AND rule_condition.Mdc = flow_rule.Mdc
            AND rule_condition.Seq = flow_rule.Seq
        JOIN drg.ConditionType AS condition_type ON condition_type.ConditionType = rule_condition.ConditionType

        INSERT INTO #Candidate (ClaimNo, Mdc, Seq, TotalConditions, MetConditions, UnknownConditions)
        SELECT ClaimNo
          , Mdc
          , Seq
          , COUNT(*)
          , SUM(CASE WHEN IsMet = 1 THEN 1 ELSE 0 END)
          , SUM(CASE WHEN IsMet IS NULL THEN 1 ELSE 0 END)
        FROM #ConditionResult
        GROUP BY ClaimNo, Mdc, Seq

        ;WITH ranked AS
        (
            SELECT candidate.ClaimNo
              , candidate.Mdc
              , candidate.Seq
              , ROW_NUMBER() OVER (PARTITION BY candidate.ClaimNo ORDER BY candidate.Seq) AS PickNo
            FROM #Candidate AS candidate
            WHERE candidate.MetConditions = candidate.TotalConditions
        )
        INSERT INTO #Winner (ClaimNo, Mdc, Seq, Section, ResultType, Result)
        SELECT ranked.ClaimNo
          , ranked.Mdc
          , ranked.Seq
          , flow_rule.Section
          , flow_rule.ResultType
          , flow_rule.Result
        FROM ranked
        JOIN #Claim AS claim ON claim.ClaimNo = ranked.ClaimNo
        JOIN drg.FlowRule AS flow_rule ON flow_rule.ID_RuleVersion = claim.ID_RuleVersion
            AND flow_rule.Mdc = ranked.Mdc
            AND flow_rule.Seq = ranked.Seq
        WHERE ranked.PickNo = 1

        -- an open rule above the winner might have applied: flag, never guess
        INSERT INTO #Message (ClaimNo, Code, Detail)
        SELECT candidate.ClaimNo
          , 901
          , CONCAT(N'MDC ', candidate.Mdc, N' rule ', candidate.Seq)
        FROM #Candidate AS candidate
        LEFT JOIN #Winner AS winner ON winner.ClaimNo = candidate.ClaimNo
        WHERE candidate.UnknownConditions > 0
            AND candidate.MetConditions + candidate.UnknownConditions = candidate.TotalConditions
            AND (winner.ClaimNo IS NULL OR candidate.Seq < winner.Seq)
        UNION ALL
        SELECT ClaimNo
          , 901
          , CONCAT(N'MDC ', Mdc, N' rule ', Seq, N': unrelated OR procedure, DC 2601-2606 needs the OR level')
        FROM #Winner
        WHERE ResultType = 'UnrelatedOr'

        INSERT INTO #RulePath (ClaimNo, StepNo, Mdc, Seq, Section, ResultType, Result)
        SELECT ClaimNo, @StepNo, Mdc, Seq, Section, ResultType, Result
        FROM #Winner

        -- SDx used to find the DC do not count for PCCL (manual Figure 11); with several, Z to A, first wins
        ;WITH matched AS
        (
            SELECT DISTINCT winner.ClaimNo
              , rule_condition.CondNo
              , condition_type.ArgKind
              , fact.ItemKind
              , fact.ItemCode
            FROM #Winner AS winner
            JOIN #Claim AS claim ON claim.ClaimNo = winner.ClaimNo
            JOIN drg.FlowRuleCondition AS rule_condition ON rule_condition.ID_RuleVersion = claim.ID_RuleVersion
                AND rule_condition.Mdc = winner.Mdc
                AND rule_condition.Seq = winner.Seq
            JOIN drg.ConditionType AS condition_type ON condition_type.ConditionType = rule_condition.ConditionType
            JOIN drg.FlowRuleConditionCode AS condition_code ON condition_code.ID_RuleVersion = rule_condition.ID_RuleVersion
                AND condition_code.Mdc = rule_condition.Mdc
                AND condition_code.Seq = rule_condition.Seq
                AND condition_code.CondNo = rule_condition.CondNo
            JOIN #Fact AS fact ON fact.ClaimNo = winner.ClaimNo
                AND fact.FactType = condition_type.FactType
                AND fact.Code = condition_code.Code
                AND fact.Mdc IN ('', winner.Mdc)
            WHERE winner.Section <> 'Split'
                AND condition_type.FactType IN ('DxPdc', 'DxAx')
                AND (condition_type.ItemKind IS NULL OR condition_type.ItemKind = fact.ItemKind)
        )
        , picked AS
        (
            SELECT ClaimNo
              , CondNo
              , ArgKind
              , ItemKind
              , ItemCode
              , MAX(CASE WHEN ItemKind = 'P' THEN 1 ELSE 0 END) OVER (PARTITION BY ClaimNo, CondNo) AS PdxMatched
              , ROW_NUMBER() OVER (PARTITION BY ClaimNo, CondNo, ItemKind ORDER BY ItemCode DESC) AS PickNo
            FROM matched
        )
        UPDATE diagnosis_row
        SET UsedForDc = 1
        FROM #Diagnosis AS diagnosis_row
        JOIN picked ON picked.ClaimNo = diagnosis_row.ClaimNo
            AND picked.ItemCode = diagnosis_row.Code
        WHERE picked.ItemKind = 'S'
            AND diagnosis_row.DropCode IS NULL
            AND (picked.ArgKind = 'CountCodes' OR (picked.PdxMatched = 0 AND picked.PickNo = 1))

        UPDATE claim
        SET Drg = CASE
                WHEN winner.ResultType = 'DRG' THEN winner.Result
                WHEN winner.ResultType = 'Suffix' THEN LEFT(claim.Dc + winner.Result, 5)
                ELSE claim.Drg
            END
          , Dc = CASE WHEN winner.ResultType = 'DC' THEN winner.Result ELSE claim.Dc END
          , Mdc = CASE
                WHEN winner.ResultType = 'Outpatient' THEN '28'
                WHEN winner.ResultType = 'UnrelatedOr' THEN '26'
                WHEN winner.ResultType IN ('DC', 'Goto', 'Suffix') THEN winner.Mdc
                ELSE claim.Mdc
            END
          , IsDone = CASE WHEN winner.ResultType IN ('DRG', 'Suffix', 'Outpatient', 'UnrelatedOr') THEN 1 ELSE claim.IsDone END
        FROM #Claim AS claim
        JOIN #Winner AS winner ON winner.ClaimNo = claim.ClaimNo

        INSERT INTO #Message (ClaimNo, Code, Detail)
        SELECT ClaimNo, 903, NULL
        FROM #Winner
        WHERE ResultType = 'Outpatient'

        -- no rule fired and none open: nothing to follow
        INSERT INTO #Message (ClaimNo, Code, Detail)
        SELECT stage.ClaimNo
          , 910
          , CONCAT(N'MDC ', stage.Mdc, N' ', stage.SectionGroup)
        FROM #Stage AS stage
        WHERE NOT EXISTS (SELECT 1 FROM #Winner AS winner WHERE winner.ClaimNo = stage.ClaimNo)

        UPDATE claim
        SET IsDone = 1
        FROM #Claim AS claim
        JOIN #Stage AS stage ON stage.ClaimNo = claim.ClaimNo
        WHERE NOT EXISTS (SELECT 1 FROM #Winner AS winner WHERE winner.ClaimNo = stage.ClaimNo)

        -- next stage: another MDC, an MDC 14 section, or Split for MDC 14 delivery and MDC 15 DCs
        INSERT INTO #NextStage (ClaimNo, Mdc, SectionGroup)
        SELECT winner.ClaimNo
          , CASE winner.ResultType
                WHEN 'Mdc' THEN winner.Result
                WHEN 'PdxMdc' THEN claim.PdxMdc
                ELSE winner.Mdc
            END
          , CASE winner.ResultType
                WHEN 'Goto' THEN winner.Result
                WHEN 'DC' THEN 'Split'
                ELSE 'Main'
            END
        FROM #Winner AS winner
        JOIN #Claim AS claim ON claim.ClaimNo = winner.ClaimNo
        WHERE winner.ResultType IN ('Mdc', 'Goto')
            OR (winner.ResultType = 'PdxMdc' AND claim.PdxMdc IS NOT NULL)
            OR (winner.ResultType = 'DC' AND ((winner.Mdc = '14' AND winner.Section = 'Delivery') OR winner.Mdc = '15'))

        UPDATE claim
        SET Mdc = next_stage.Mdc
        FROM #Claim AS claim
        JOIN #NextStage AS next_stage ON next_stage.ClaimNo = claim.ClaimNo

        TRUNCATE TABLE #Stage
        INSERT INTO #Stage (ClaimNo, Mdc, SectionGroup)
        SELECT ClaimNo, Mdc, SectionGroup
        FROM #NextStage
    END

    INSERT INTO #Message (ClaimNo, Code, Detail)
    SELECT ClaimNo, 910, N'too many steps'
    FROM #Stage

    UPDATE claim
    SET IsDone = 1
    FROM #Claim AS claim
    JOIN #Stage AS stage ON stage.ClaimNo = claim.ClaimNo

    -- PDC: the one that decided the rule path, else the PDx's PDC in the final MDC
    UPDATE claim
    SET Pdc = COALESCE(rule_pdc.Pdc, pdx_pdc.Pdc)
    FROM #Claim AS claim
    OUTER APPLY (
        SELECT TOP (1) fact.Code AS Pdc
        FROM #RulePath AS rule_path
        JOIN drg.FlowRuleCondition AS rule_condition ON rule_condition.ID_RuleVersion = claim.ID_RuleVersion
            AND rule_condition.Mdc = rule_path.Mdc
            AND rule_condition.Seq = rule_path.Seq
        JOIN drg.ConditionType AS condition_type ON condition_type.ConditionType = rule_condition.ConditionType
        JOIN drg.FlowRuleConditionCode AS condition_code ON condition_code.ID_RuleVersion = rule_condition.ID_RuleVersion
            AND condition_code.Mdc = rule_condition.Mdc
            AND condition_code.Seq = rule_condition.Seq
            AND condition_code.CondNo = rule_condition.CondNo
        JOIN #Fact AS fact ON fact.ClaimNo = claim.ClaimNo
            AND fact.FactType = condition_type.FactType
            AND fact.Code = condition_code.Code
            AND fact.Mdc = rule_path.Mdc
        WHERE rule_path.ClaimNo = claim.ClaimNo
            AND rule_path.Section NOT IN ('PreMdc', 'Split')
            AND condition_type.FactType IN ('DxPdc', 'ProcPdc')
            AND (condition_type.ItemKind IS NULL OR condition_type.ItemKind = fact.ItemKind)
        ORDER BY rule_path.StepNo DESC, rule_condition.CondNo
    ) AS rule_pdc
    OUTER APPLY (
        SELECT MIN(diagnosis_pdc.Pdc) AS Pdc
        FROM drg.DiagnosisPdc AS diagnosis_pdc
        WHERE diagnosis_pdc.ID_RuleVersion = claim.ID_RuleVersion
            AND diagnosis_pdc.Mdc = claim.Mdc
            AND diagnosis_pdc.Icd10 = claim.Pdx
    ) AS pdx_pdc
    WHERE claim.ErrorCode IS NULL

    ---------------------------------------------------------------------------------------- 6 severity
    -- CCL per SDx (manual Figure 11): not in C1 -> 0, PDx in its exclusion list -> 0, else C2 row x C3 column in C4
    INSERT INTO #Cc (ClaimNo, Code, Ccl, IsKept)
    SELECT DISTINCT claim.ClaimNo
      , diagnosis_row.Code
      , cc_level.Ccl
      , CASE WHEN cc_level.Ccl > 0 THEN 1 ELSE 0 END
    FROM #Claim AS claim
    JOIN #Diagnosis AS diagnosis_row ON diagnosis_row.ClaimNo = claim.ClaimNo
    CROSS APPLY (
        SELECT CAST(CASE
                WHEN NOT EXISTS (SELECT 1
                                 FROM drg.CcExclusion AS cc_exclusion
                                 WHERE cc_exclusion.ID_RuleVersion = claim.ID_RuleVersion
                                     AND cc_exclusion.CcCode = diagnosis_row.Code) THEN 0
                WHEN EXISTS (SELECT 1
                             FROM drg.CcExclusion AS cc_exclusion
                             WHERE cc_exclusion.ID_RuleVersion = claim.ID_RuleVersion
                                 AND cc_exclusion.CcCode = diagnosis_row.Code
                                 AND cc_exclusion.PdxExcluded = claim.Pdx) THEN 0
                ELSE ISNULL((SELECT ccl_matrix.Ccl
                             FROM drg.CcRow AS cc_row
                             JOIN drg.DcColumn AS dc_column ON dc_column.ID_RuleVersion = cc_row.ID_RuleVersion
                                 AND dc_column.Dc = claim.Dc
                             JOIN drg.CclMatrix AS ccl_matrix ON ccl_matrix.ID_RuleVersion = cc_row.ID_RuleVersion
                                 AND ccl_matrix.CcRow = cc_row.CcRow
                                 AND ccl_matrix.DcColumn = dc_column.DcColumn
                             WHERE cc_row.ID_RuleVersion = claim.ID_RuleVersion
                                 AND cc_row.CcCode = diagnosis_row.Code), 0)
            END AS TINYINT) AS Ccl
    ) AS cc_level
    WHERE claim.IsDone = 0
        AND claim.Dc IS NOT NULL
        AND claim.Drg IS NULL
        AND diagnosis_row.DropCode IS NULL
        AND diagnosis_row.UsedForDc = 0

    -- recursive exclusion (manual step 2): highest CCL first, ties Z to A; a lower CC whose exclusion
    -- list holds a kept higher CC is dropped
    ;WITH ranked AS
    (
        SELECT RankNo
          , ROW_NUMBER() OVER (PARTITION BY ClaimNo ORDER BY Ccl DESC, Code DESC) AS NewRankNo
        FROM #Cc
        WHERE IsKept = 1
    )
    UPDATE ranked
    SET RankNo = NewRankNo

    SELECT @MaxRankNo = MAX(RankNo) FROM #Cc WHERE RankNo IS NOT NULL
    WHILE @RankNo < ISNULL(@MaxRankNo, 0) BEGIN
        UPDATE lower_cc
        SET IsKept = 0
        FROM #Cc AS lower_cc
        JOIN #Cc AS higher_cc ON higher_cc.ClaimNo = lower_cc.ClaimNo
            AND higher_cc.RankNo = @RankNo
            AND higher_cc.IsKept = 1
        JOIN #Claim AS claim ON claim.ClaimNo = lower_cc.ClaimNo
        WHERE lower_cc.IsKept = 1
            AND lower_cc.RankNo > @RankNo
            AND EXISTS (SELECT 1
                        FROM drg.CcExclusion AS cc_exclusion
                        WHERE cc_exclusion.ID_RuleVersion = claim.ID_RuleVersion
                            AND cc_exclusion.CcCode = lower_cc.Code
                            AND cc_exclusion.PdxExcluded = higher_cc.Code)
        SET @RankNo = @RankNo + 1
    END

    ;WITH positioned AS
    (
        SELECT PositionNo
          , ROW_NUMBER() OVER (PARTITION BY ClaimNo ORDER BY RankNo) AS NewPositionNo
        FROM #Cc
        WHERE IsKept = 1
    )
    UPDATE positioned
    SET PositionNo = NewPositionNo

    -- PCCL (manual step 3, Annex C5): highest PCCL whose CCL row the claim meets or beats at every position
    ;WITH claim_ccl AS
    (
        SELECT ClaimNo
          , MAX(CASE WHEN PositionNo = 1 THEN Ccl ELSE 0 END) AS Ccl1
          , MAX(CASE WHEN PositionNo = 2 THEN Ccl ELSE 0 END) AS Ccl2
          , MAX(CASE WHEN PositionNo = 3 THEN Ccl ELSE 0 END) AS Ccl3
          , MAX(CASE WHEN PositionNo = 4 THEN Ccl ELSE 0 END) AS Ccl4
          , MAX(CASE WHEN PositionNo = 5 THEN Ccl ELSE 0 END) AS Ccl5
          , MAX(CASE WHEN PositionNo = 6 THEN Ccl ELSE 0 END) AS Ccl6
        FROM #Cc
        WHERE IsKept = 1
        GROUP BY ClaimNo
    )
    UPDATE claim
    SET Pccl = ISNULL(pccl_pick.Pccl, 0)
    FROM #Claim AS claim
    LEFT JOIN claim_ccl ON claim_ccl.ClaimNo = claim.ClaimNo
    OUTER APPLY (
        SELECT MAX(pccl_rule.Pccl) AS Pccl
        FROM drg.PcclRule AS pccl_rule
        WHERE pccl_rule.ID_RuleVersion = claim.ID_RuleVersion
            AND claim_ccl.Ccl1 >= pccl_rule.Ccl1
            AND claim_ccl.Ccl2 >= pccl_rule.Ccl2
            AND claim_ccl.Ccl3 >= pccl_rule.Ccl3
            AND claim_ccl.Ccl4 >= pccl_rule.Ccl4
            AND claim_ccl.Ccl5 >= pccl_rule.Ccl5
            AND claim_ccl.Ccl6 >= pccl_rule.Ccl6
    ) AS pccl_pick
    WHERE claim.IsDone = 0
        AND claim.Dc IS NOT NULL
        AND claim.Drg IS NULL

    INSERT INTO #Message (ClaimNo, Code, Detail)
    SELECT ClaimNo
      , 902
      , CONCAT(COUNT(*), N' CCs kept')
    FROM #Cc
    WHERE IsKept = 1
    GROUP BY ClaimNo
    HAVING COUNT(*) > 6

    ---------------------------------------------------------------------------------------- 7 DRG
    -- manual Figure 13: one DRG in the DC -> it; else the lowest last digit at or above the PCCL
    UPDATE claim
    SET Drg = drg_pick.Drg
      , IsDone = 1
    FROM #Claim AS claim
    CROSS APPLY (
        SELECT CASE
                WHEN COUNT(*) = 1 THEN MIN(dc_drg.Drg)
                ELSE COALESCE(NULLIF(MIN(dc_drg.AtOrAbovePccl), 'ZZZZZ'), NULLIF(MAX(dc_drg.WithLevel), ''))
            END AS Drg
        FROM (
            SELECT drg_row.Drg
              , CASE WHEN RIGHT(drg_row.Drg, 1) <> '9' AND CAST(RIGHT(drg_row.Drg, 1) AS INT) >= claim.Pccl THEN drg_row.Drg ELSE 'ZZZZZ' END AS AtOrAbovePccl
              , CASE WHEN RIGHT(drg_row.Drg, 1) <> '9' THEN drg_row.Drg ELSE '' END AS WithLevel
            FROM drg.Drg AS drg_row
            WHERE drg_row.ID_RuleVersion = claim.ID_RuleVersion
                AND drg_row.Dc = claim.Dc
        ) AS dc_drg
    ) AS drg_pick
    WHERE claim.IsDone = 0
        AND claim.Dc IS NOT NULL
        AND claim.Drg IS NULL

    UPDATE claim
    SET Dc = drg_row.Dc
      , Mdc = drg_row.Mdc
    FROM #Claim AS claim
    JOIN drg.Drg AS drg_row ON drg_row.ID_RuleVersion = claim.ID_RuleVersion
        AND drg_row.Drg = claim.Drg

    ---------------------------------------------------------------------------------------- messages
    INSERT INTO #Message (ClaimNo, Code, Detail)
    SELECT ClaimNo, ErrorCode, NULL
    FROM #Claim
    WHERE ErrorCode IS NOT NULL
    UNION ALL
    SELECT ClaimNo, DropCode, CONCAT(N'SDx ', Seq, N': ', Code)
    FROM #Diagnosis
    WHERE DropCode IS NOT NULL
    UNION ALL
    SELECT ClaimNo, DropCode, CONCAT(N'procedure ', Seq, N': ', CodeText)
    FROM #Procedure
    WHERE DropCode IS NOT NULL
    UNION ALL
    SELECT ClaimNo, 905, CONCAT(N'procedure ', Seq, N': ', CodeText)
    FROM #Procedure
    WHERE ExtensionDefaulted = 1
        AND DropCode IS NULL

    ---------------------------------------------------------------------------------------- results
    SELECT claim.ClaimNo
      , claim.ClaimKey
      , claim.ID_RuleVersion AS RuleVersion
      , rule_version.AnnexBSha256
      , rule_version.AnnexCSha256
      , rule_version.FlowRulesSha256
      , claim.PdxOriginal
      , claim.Pdx
      , claim.Mdc
      , claim.Pdc
      , claim.Dc
      , claim.Pccl
      , claim.Drg
      , drg_row.DrgName
      , claim.ErrorCode
      , error_message.Description AS ErrorDescription
      , CAST(CASE WHEN EXISTS (SELECT 1
                               FROM #Message AS message
                               JOIN drg.GrouperMessage AS grouper_message ON grouper_message.Code = message.Code
                               WHERE message.ClaimNo = claim.ClaimNo
                                   AND grouper_message.NeedsReview = 1) THEN 1 ELSE 0 END AS BIT) AS NeedsReview
      , claim.Age
      , claim.AgeDays
      , claim.LosHours
      , claim.LosDays
    FROM #Claim AS claim
    LEFT JOIN pipeline.RuleVersion AS rule_version ON rule_version.ID = claim.ID_RuleVersion
    LEFT JOIN drg.Drg AS drg_row ON drg_row.ID_RuleVersion = claim.ID_RuleVersion
        AND drg_row.Drg = claim.Drg
    LEFT JOIN drg.GrouperMessage AS error_message ON error_message.Code = claim.ErrorCode
    ORDER BY claim.ClaimNo

    SELECT rule_path.ClaimNo
      , rule_path.StepNo
      , rule_path.Mdc
      , rule_path.Seq
      , rule_path.Section
      , flow_rule.Conditions
      , rule_path.ResultType
      , rule_path.Result
      , flow_rule.SourcePage
    FROM #RulePath AS rule_path
    JOIN #Claim AS claim ON claim.ClaimNo = rule_path.ClaimNo
    JOIN drg.FlowRule AS flow_rule ON flow_rule.ID_RuleVersion = claim.ID_RuleVersion
        AND flow_rule.Mdc = rule_path.Mdc
        AND flow_rule.Seq = rule_path.Seq
    ORDER BY rule_path.ClaimNo, rule_path.StepNo

    SELECT ClaimNo
      , Code
      , Ccl
      , IsKept
    FROM #Cc
    ORDER BY ClaimNo, Ccl DESC, Code DESC

    SELECT message.ClaimNo
      , message.Code
      , grouper_message.MessageType
      , grouper_message.Description
      , message.Detail
    FROM #Message AS message
    JOIN drg.GrouperMessage AS grouper_message ON grouper_message.Code = message.Code
    ORDER BY message.ClaimNo, message.Code
END
GO
