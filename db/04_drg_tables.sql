--=====================================================================================================
--                                            drg Diagnosis
--=====================================================================================================
-- Purpose:  ICD-10 codes with PDx flag, sex, ages and MDC. A code can be in two MDCs (12 male / 13
--           female).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.Diagnosis') IS NULL
CREATE TABLE drg.Diagnosis (
    ID_RuleVersion      INT                             NOT NULL
  , Icd10               VARCHAR(10)                     NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Description         NVARCHAR(400)                   NULL
  , AcceptablePdx       BIT                             NOT NULL
  , Sex                 CHAR(1)                         NULL
  , MinAge              INT                             NULL
  , MaxAge              INT                             NULL
  , MinAgeDays          INT                             NULL
  , CONSTRAINT PK_Diagnosis             PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd10, Mdc)
  , CONSTRAINT CK_Diagnosis_Sex CHECK (Sex IN ('M', 'F'))
)
GO

--=====================================================================================================
--                                           drg ProcedureMap
--=====================================================================================================
-- Purpose:  RVS code to ICD-9-CM codes (one row per pair).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ProcedureMap') IS NULL
CREATE TABLE drg.ProcedureMap (
    ID_RuleVersion      INT                             NOT NULL
  , RvsCode             VARCHAR(10)                     NOT NULL
  , Icd9                VARCHAR(10)                     NOT NULL
  , ValidSex            CHAR(1)                         NULL
  , CONSTRAINT PK_ProcedureMap          PRIMARY KEY CLUSTERED (ID_RuleVersion, RvsCode, Icd9)
)
GO

--=====================================================================================================
--                                           drg ProcedurePdc
--=====================================================================================================
-- Purpose:  ICD-9-CM procedure to MDC and PDC with hierarchy score.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ProcedurePdc') IS NULL
CREATE TABLE drg.ProcedurePdc (
    ID_RuleVersion      INT                             NOT NULL
  , Icd9                VARCHAR(10)                     NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Pdc                 VARCHAR(6)                      NOT NULL
  , HierarchyScore      INT                             NULL
  , CONSTRAINT PK_ProcedurePdc          PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd9, Mdc, Pdc)
)
GO

--=====================================================================================================
--                                           drg DiagnosisPdc
--=====================================================================================================
-- Purpose:  Diagnosis to medical PDC per MDC (Annex B).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.DiagnosisPdc') IS NULL
CREATE TABLE drg.DiagnosisPdc (
    ID_RuleVersion      INT                             NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Icd10               VARCHAR(10)                     NOT NULL
  , Pdc                 VARCHAR(6)                      NOT NULL
  , CONSTRAINT PK_DiagnosisPdc          PRIMARY KEY CLUSTERED (ID_RuleVersion, Mdc, Icd10)
)
GO

--=====================================================================================================
--                                           drg DiagnosisAx
--=====================================================================================================
-- Purpose:  Diagnosis auxiliary clusters.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.DiagnosisAx') IS NULL
CREATE TABLE drg.DiagnosisAx (
    ID_RuleVersion      INT                             NOT NULL
  , Icd10               VARCHAR(10)                     NOT NULL
  , Ax                  VARCHAR(6)                      NOT NULL
  , CONSTRAINT PK_DiagnosisAx           PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd10, Ax)
)
GO

--=====================================================================================================
--                                           drg ProcedureAx
--=====================================================================================================
-- Purpose:  Procedure auxiliary clusters, ICD-9 leading zeros restored where a known code matches.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ProcedureAx') IS NULL
CREATE TABLE drg.ProcedureAx (
    ID_RuleVersion      INT                             NOT NULL
  , Icd9                VARCHAR(10)                     NOT NULL
  , Ax                  VARCHAR(6)                      NOT NULL
  , Icd9Raw             VARCHAR(50)                     NOT NULL
  , IsRepaired          BIT                             NOT NULL
  , CONSTRAINT PK_ProcedureAx           PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd9, Ax)
)
GO

--=====================================================================================================
--                                          drg DaggerAsterisk
--=====================================================================================================
-- Purpose:  Dagger-asterisk substitution pairs.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.DaggerAsterisk') IS NULL
CREATE TABLE drg.DaggerAsterisk (
    ID_RuleVersion      INT                             NOT NULL
  , Dagger              VARCHAR(10)                     NOT NULL
  , Asterisk            VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_DaggerAsterisk        PRIMARY KEY CLUSTERED (ID_RuleVersion, Dagger, Asterisk)
)
GO

--=====================================================================================================
--                                           drg CcExclusion
--=====================================================================================================
-- Purpose:  CC codes and the PDx that cancel them.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.CcExclusion') IS NULL
CREATE TABLE drg.CcExclusion (
    ID_RuleVersion      INT                             NOT NULL
  , CcCode              VARCHAR(10)                     NOT NULL
  , PdxExcluded         VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_CcExclusion           PRIMARY KEY CLUSTERED (ID_RuleVersion, CcCode, PdxExcluded)
)
GO

--=====================================================================================================
--                                              drg CcRow
--=====================================================================================================
-- Purpose:  CC code to CCL matrix row.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.CcRow') IS NULL
CREATE TABLE drg.CcRow (
    ID_RuleVersion      INT                             NOT NULL
  , CcCode              VARCHAR(10)                     NOT NULL
  , CcRow               INT                             NOT NULL
  , CONSTRAINT PK_CcRow                 PRIMARY KEY CLUSTERED (ID_RuleVersion, CcCode)
)
GO

--=====================================================================================================
--                                             drg DcColumn
--=====================================================================================================
-- Purpose:  DC to CCL matrix column.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.DcColumn') IS NULL
CREATE TABLE drg.DcColumn (
    ID_RuleVersion      INT                             NOT NULL
  , Dc                  CHAR(4)                         NOT NULL
  , Description         NVARCHAR(400)                   NULL
  , DcColumn            INT                             NOT NULL
  , CONSTRAINT PK_DcColumn              PRIMARY KEY CLUSTERED (ID_RuleVersion, Dc)
)
GO

--=====================================================================================================
--                                            drg CclMatrix
--=====================================================================================================
-- Purpose:  CCL value for each CC row and DC column.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.CclMatrix') IS NULL
CREATE TABLE drg.CclMatrix (
    ID_RuleVersion      INT                             NOT NULL
  , CcRow               INT                             NOT NULL
  , DcColumn            INT                             NOT NULL
  , Ccl                 TINYINT                         NOT NULL
  , CONSTRAINT PK_CclMatrix             PRIMARY KEY CLUSTERED (ID_RuleVersion, CcRow, DcColumn)
  , CONSTRAINT CK_CclMatrix_Ccl CHECK (Ccl BETWEEN 0 AND 4)
)
GO

--=====================================================================================================
--                                            drg PcclTable
--=====================================================================================================
-- Purpose:  CCL combination (highest first, comma list) to PCCL.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.PcclTable') IS NULL
CREATE TABLE drg.PcclTable (
    ID_RuleVersion      INT                             NOT NULL
  , CclList             VARCHAR(20)                     NOT NULL
  , Pccl                TINYINT                         NOT NULL
  , CONSTRAINT PK_PcclTable             PRIMARY KEY CLUSTERED (ID_RuleVersion, CclList)
  , CONSTRAINT CK_PcclTable_Pccl CHECK (Pccl BETWEEN 0 AND 4)
)
GO

--=====================================================================================================
--                                               drg Drg
--=====================================================================================================
-- Purpose:  DRG list with DC and MDC.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.Drg') IS NULL
CREATE TABLE drg.Drg (
    ID_RuleVersion      INT                             NOT NULL
  , Drg                 CHAR(5)                         NOT NULL
  , DrgName             NVARCHAR(400)                   NOT NULL
  , DrgType             VARCHAR(20)                     NOT NULL
  , Dc                  CHAR(4)                         NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , CONSTRAINT PK_Drg                   PRIMARY KEY CLUSTERED (ID_RuleVersion, Drg)
)
GO

--=====================================================================================================
--                                           drg Combination
--=====================================================================================================
-- Purpose:  Combination procedure codes.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.Combination') IS NULL
CREATE TABLE drg.Combination (
    ID_RuleVersion      INT                             NOT NULL
  , CombiCode           VARCHAR(10)                     NOT NULL
  , Code1               VARCHAR(10)                     NOT NULL
  , Code2               VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_Combination           PRIMARY KEY CLUSTERED (ID_RuleVersion, CombiCode)
)
GO

--=====================================================================================================
--                                            drg ErrorCode
--=====================================================================================================
-- Purpose:  Grouper error codes.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ErrorCode') IS NULL
CREATE TABLE drg.ErrorCode (
    ID_RuleVersion      INT                             NOT NULL
  , Code                VARCHAR(10)                     NOT NULL
  , Description         NVARCHAR(400)                   NULL
  , Solution            NVARCHAR(1000)                  NULL
  , CONSTRAINT PK_ErrorCode             PRIMARY KEY CLUSTERED (ID_RuleVersion, Code)
)
GO

--=====================================================================================================
--                                            drg TraumaSite
--=====================================================================================================
-- Purpose:  Trauma diagnoses (MDC 24) with their body site: 1 head, 2 chest, 3 abdominal, 4 kidney,
--           5 urinary system, 6 pelvis or spine, 7 upper limb, 8 lower limb, 0 not significant.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.TraumaSite') IS NULL
CREATE TABLE drg.TraumaSite (
    ID_RuleVersion      INT                             NOT NULL
  , Icd10               VARCHAR(10)                     NOT NULL
  , Site                TINYINT                         NOT NULL
  , CONSTRAINT PK_TraumaSite            PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd10)
  , CONSTRAINT CK_TraumaSite_Site       CHECK (Site BETWEEN 0 AND 8)
)
GO

--=====================================================================================================
--                                           drg ConditionType
--=====================================================================================================
-- Purpose:  The condition types a flowchart rule may use: the contract between data\flow_rules.csv and
--           the grouper engine, which implements exactly these. Not PhilHealth data, so not versioned.
--           ArgKind: None (flag), Number (operator + number), Codes (= code list split by |),
--           CountCodes (= code list, then operator + number, e.g. ProcAxCount=8PCX|8PDX>1).
--           CodeSource: where every code must exist (checked by test.spRuleVersion_Check).
--           SourceMissing: needs a table PhilHealth does not publish (OR procedure level, trauma
--           procedure site), so rules using it are open: the grouper warns instead of guessing.
--           FactType / ItemKind: which claim facts drg.spClaim_Group matches the codes against
--           (ItemKind P = PDx only, S = SDx only, NULL = any item).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
-- 2026-12-17  Jay Jorney Pua          Added FactType and ItemKind for the grouper.
--=====================================================================================================
IF OBJECT_ID('drg.ConditionType') IS NULL
CREATE TABLE drg.ConditionType (
    ConditionType       VARCHAR(30)                     NOT NULL
  , ArgKind             VARCHAR(10)                     NOT NULL
  , CodeSource          VARCHAR(10)                     NULL
  , SourceMissing       BIT                             NOT NULL
  , Description         NVARCHAR(200)                   NOT NULL
  , FactType            VARCHAR(10)                     NULL
  , ItemKind            CHAR(1)                         NULL
  , CONSTRAINT PK_ConditionType         PRIMARY KEY CLUSTERED (ConditionType)
  , CONSTRAINT CK_ConditionType_ArgKind CHECK (ArgKind IN ('None', 'Number', 'Codes', 'CountCodes'))
  , CONSTRAINT CK_ConditionType_CodeSource CHECK (CodeSource IN ('DxPdc', 'DxAx', 'ProcPdc', 'ProcAx'))
)
GO

-- databases deployed before FactType / ItemKind existed
IF COL_LENGTH('drg.ConditionType', 'FactType') IS NULL
    ALTER TABLE drg.ConditionType ADD FactType VARCHAR(10) NULL, ItemKind CHAR(1) NULL
GO

MERGE drg.ConditionType AS target
USING (VALUES
    ('LosHours', 'Number', NULL, 0, N'length of stay in hours', NULL, NULL)
  , ('LosDays', 'Number', NULL, 0, N'length of stay in days', NULL, NULL)
  , ('Age', 'Number', NULL, 0, N'age in years', NULL, NULL)
  , ('AgeDays', 'Number', NULL, 0, N'age in days', NULL, NULL)
  , ('AdmWtG', 'Number', NULL, 0, N'admission weight in grams', NULL, NULL)
  , ('MdcProcOrLevel', 'Number', NULL, 1, N'highest OR procedure level of a procedure in this MDC', NULL, NULL)
  , ('DxTraumaSites', 'Number', NULL, 0, N'distinct significant trauma body sites (1-8) over PDx and SDx', NULL, NULL)
  , ('ProcTraumaSites', 'Number', NULL, 1, N'distinct significant trauma procedure sites (A-J)', NULL, NULL)
  , ('PdxPdc', 'Codes', 'DxPdc', 0, N'PDx is in the PDC', 'DxPdc', 'P')
  , ('DxPdc', 'Codes', 'DxPdc', 0, N'PDx or an SDx is in the PDC', 'DxPdc', NULL)
  , ('PdxMdc', 'Codes', NULL, 0, N'MDC of the PDx', 'PdxMdc', NULL)
  , ('PdxAx', 'Codes', 'DxAx', 0, N'PDx has the AX', 'DxAx', 'P')
  , ('SdxAx', 'Codes', 'DxAx', 0, N'an SDx has the AX', 'DxAx', 'S')
  , ('DxAx', 'Codes', 'DxAx', 0, N'PDx or an SDx has the AX', 'DxAx', NULL)
  , ('ProcPdc', 'Codes', 'ProcPdc', 0, N'a procedure is in the PDC', 'ProcPdc', NULL)
  , ('ProcAx', 'Codes', 'ProcAx', 0, N'a procedure has the AX', 'ProcAx', NULL)
  , ('ProcSite', 'Codes', NULL, 1, N'a trauma procedure is in the site (A-J)', NULL, NULL)
  , ('DischType', 'Codes', NULL, 0, N'discharge type (4 = transferred, 8 and 9 = died)', 'DischType', NULL)
  , ('SdxAxCount', 'CountCodes', 'DxAx', 0, N'number of SDx with the AX', 'DxAx', 'S')
  , ('DxAxCount', 'CountCodes', 'DxAx', 0, N'number of diagnoses (PDx and SDx) with the AX', 'DxAx', NULL)
  , ('ProcAxCount', 'CountCodes', 'ProcAx', 0, N'number of procedures with the AX', 'ProcAx', NULL)
  , ('AnyOrProc', 'None', NULL, 0, N'any OR procedure', NULL, NULL)
  , ('NoAdmWt', 'None', NULL, 0, N'admission weight not given', NULL, NULL)
  , ('PdxTrauma', 'None', NULL, 0, N'PDx is a trauma code (MDC 24 site table)', NULL, NULL)
  , ('UnacceptableObCombination', 'None', NULL, 0, N'obstetric codes that may not be combined (manual 2.3 rule 3)', NULL, NULL)
  , ('Else', 'None', NULL, 0, N'always true: last row of a section', NULL, NULL)
) AS source (ConditionType, ArgKind, CodeSource, SourceMissing, Description, FactType, ItemKind)
    ON target.ConditionType = source.ConditionType
WHEN MATCHED AND (target.ArgKind <> source.ArgKind OR ISNULL(target.CodeSource, '') <> ISNULL(source.CodeSource, '')
        OR target.SourceMissing <> source.SourceMissing OR target.Description <> source.Description
        OR ISNULL(target.FactType, '') <> ISNULL(source.FactType, '') OR ISNULL(target.ItemKind, '') <> ISNULL(source.ItemKind, '')) THEN
    UPDATE SET ArgKind = source.ArgKind
      , CodeSource = source.CodeSource
      , SourceMissing = source.SourceMissing
      , Description = source.Description
      , FactType = source.FactType
      , ItemKind = source.ItemKind
WHEN NOT MATCHED BY TARGET THEN
    INSERT (ConditionType, ArgKind, CodeSource, SourceMissing, Description, FactType, ItemKind)
    VALUES (source.ConditionType, source.ArgKind, source.CodeSource, source.SourceMissing, source.Description, source.FactType, source.ItemKind)
WHEN NOT MATCHED BY SOURCE THEN
    DELETE
;
GO


--=====================================================================================================
--                                             drg FlowRule
--=====================================================================================================
-- Purpose:  Flowchart rules: per MDC and section, the first row (by Seq) whose conditions all hold
--           gives the result. Sections: PreMdc, Surgical, Medical, MDC 14 Delivery / Postpartum /
--           Antenatal (reached by Goto), Split (MDC 14 delivery DCs and MDC 15: suffix digit
--           instead of PCCL). IsOpen = the rule needs a table PhilHealth does not publish
--           (unrelated OR procedure, OR level, trauma procedure site); the grouper warns instead of
--           guessing.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.FlowRule') IS NULL
CREATE TABLE drg.FlowRule (
    ID_RuleVersion      INT                             NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Seq                 INT                             NOT NULL
  , Section             VARCHAR(20)                     NOT NULL
  , Conditions          NVARCHAR(1000)                  NOT NULL
  , ResultType          VARCHAR(20)                     NOT NULL
  , Result              VARCHAR(10)                     NULL
  , SourcePage          INT                             NULL
  , Note                NVARCHAR(400)                   NULL
  , IsOpen              BIT                             NOT NULL
  , CONSTRAINT PK_FlowRule              PRIMARY KEY CLUSTERED (ID_RuleVersion, Mdc, Seq)
)
GO

--=====================================================================================================
--                                        drg FlowRuleCondition
--=====================================================================================================
-- Purpose:  The conditions of each flowchart rule, parsed (all must hold). Codes is a | list.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.FlowRuleCondition') IS NULL
CREATE TABLE drg.FlowRuleCondition (
    ID_RuleVersion      INT                             NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Seq                 INT                             NOT NULL
  , CondNo              TINYINT                         NOT NULL
  , ConditionText       NVARCHAR(200)                   NOT NULL
  , ConditionType       VARCHAR(30)                     NOT NULL
  , Operator            VARCHAR(2)                      NULL
  , Codes               VARCHAR(200)                    NULL
  , Number              INT                             NULL
  , CONSTRAINT PK_FlowRuleCondition     PRIMARY KEY CLUSTERED (ID_RuleVersion, Mdc, Seq, CondNo)
)
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProcedureMap_Icd9' AND object_id = OBJECT_ID('drg.ProcedureMap'))
    CREATE INDEX IX_ProcedureMap_Icd9 ON drg.ProcedureMap (ID_RuleVersion, Icd9)
GO

--=====================================================================================================
--                                       drg FlowRuleConditionCode
--=====================================================================================================
-- Purpose:  The code list of each flowchart condition split into one row per code (4PA|4PB -> 2 rows),
--           so the grouper matches claim facts to rules with an indexed join instead of string search.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.FlowRuleConditionCode') IS NULL
CREATE TABLE drg.FlowRuleConditionCode (
    ID_RuleVersion      INT                             NOT NULL
  , Mdc                 CHAR(2)                         NOT NULL
  , Seq                 INT                             NOT NULL
  , CondNo              TINYINT                         NOT NULL
  , Code                VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_FlowRuleConditionCode PRIMARY KEY CLUSTERED (ID_RuleVersion, Mdc, Seq, CondNo, Code)
)
GO

--=====================================================================================================
--                                             drg PcclRule
--=====================================================================================================
-- Purpose:  Annex C5 (CCL combination -> PCCL) with one column per position. A claim gets the highest
--           PCCL of the rows its sorted CCL list meets or beats at every position (missing = 0).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.PcclRule') IS NULL
CREATE TABLE drg.PcclRule (
    ID_RuleVersion      INT                             NOT NULL
  , CclList             VARCHAR(20)                     NOT NULL
  , Pccl                TINYINT                         NOT NULL
  , Ccl1                TINYINT                         NOT NULL
  , Ccl2                TINYINT                         NOT NULL
  , Ccl3                TINYINT                         NOT NULL
  , Ccl4                TINYINT                         NOT NULL
  , Ccl5                TINYINT                         NOT NULL
  , Ccl6                TINYINT                         NOT NULL
  , CONSTRAINT PK_PcclRule              PRIMARY KEY CLUSTERED (ID_RuleVersion, CclList)
)
GO

--=====================================================================================================
--                                          drg GrouperMessage
--=====================================================================================================
-- Purpose:  Error and warning codes the grouper returns. 401-418 and 501-508 typed from the manual
--           (Implementation Manual 10_2026, section 3.1, Tables 4 and 5); the manual's sha256 is pinned
--           in config\sources.json so a new manual stops the pipeline until these are re-checked.
--           9xx are this grouper's own (open rules, unpublished formula, outpatient).
--           NeedsReview = the result may be wrong because PhilHealth did not publish what it needs.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.GrouperMessage') IS NULL
CREATE TABLE drg.GrouperMessage (
    Code                SMALLINT                        NOT NULL
  , MessageType         VARCHAR(10)                     NOT NULL
  , Drg                 CHAR(5)                         NULL
  , NeedsReview         BIT                             NOT NULL
  , Description         NVARCHAR(200)                   NOT NULL
  , Source              VARCHAR(50)                     NOT NULL
  , CONSTRAINT PK_GrouperMessage        PRIMARY KEY CLUSTERED (Code)
  , CONSTRAINT CK_GrouperMessage_Type   CHECK (MessageType IN ('Error', 'Warning'))
)
GO

MERGE drg.GrouperMessage AS target
USING (VALUES
    (401, 'Error', '26509', 0, N'No primary diagnosis', 'Manual Table 4')
  , (402, 'Error', '26509', 0, N'No data for sex, or sex is not M or F', 'Manual Table 4')
  , (403, 'Error', '26539', 0, N'No date of birth, age could not be calculated', 'Manual Table 4')
  , (404, 'Error', '26509', 0, N'Admission date and time missing or invalid', 'Manual Table 4')
  , (406, 'Error', '26509', 0, N'Discharge date and time missing or invalid', 'Manual Table 4')
  , (408, 'Error', '26509', 0, N'No discharge type, or discharge type not in the list', 'Manual Table 4')
  , (409, 'Error', '26509', 0, N'No admission weight for a newborn (< 28 days old)', 'Manual Table 4')
  , (411, 'Error', '26509', 0, N'Primary diagnosis is not a valid ICD-10 code', 'Manual Table 4')
  , (412, 'Error', '26509', 0, N'Primary diagnosis is an external cause (V, W, X, Y)', 'Manual Table 4')
  , (413, 'Error', '26519', 0, N'Primary diagnosis not acceptable for inpatients', 'Manual Table 4')
  , (414, 'Error', '26509', 0, N'Primary diagnosis conflicts with age', 'Manual Table 4')
  , (415, 'Error', '26509', 0, N'Primary diagnosis conflicts with sex', 'Manual Table 4')
  , (416, 'Error', '26539', 0, N'Invalid age (below 0 or above 124 years)', 'Manual Table 4')
  , (417, 'Error', '26509', 0, N'Length of stay error (discharge before admission)', 'Manual Table 4')
  , (418, 'Error', '26509', 0, N'Admission weight below 0.3 kg for a newborn', 'Manual Table 4')
  , (501, 'Warning', NULL, 0, N'Invalid secondary diagnosis, not used', 'Manual Table 5')
  , (502, 'Warning', NULL, 0, N'Secondary diagnosis same as primary diagnosis, not used', 'Manual Table 5')
  , (503, 'Warning', NULL, 0, N'Duplicate secondary diagnosis, not used', 'Manual Table 5')
  , (504, 'Warning', NULL, 0, N'Secondary diagnosis conflicts with age, not used', 'Manual Table 5')
  , (505, 'Warning', NULL, 0, N'Secondary diagnosis conflicts with sex, not used', 'Manual Table 5')
  , (506, 'Warning', NULL, 0, N'Invalid procedure, not used', 'Manual Table 5')
  , (507, 'Warning', NULL, 0, N'Duplicate procedure, not used', 'Manual Table 5')
  , (508, 'Warning', NULL, 0, N'Procedure conflicts with sex, not used', 'Manual Table 5')
  , (901, 'Warning', NULL, 1, N'A flowchart rule needs a table PhilHealth does not publish (OR procedure level or trauma procedure site); result not guessed', 'PH-DRG')
  , (902, 'Warning', NULL, 1, N'More than 6 CCs: PCCL taken from the first 6, the manual formula (Appendix C6) is not published', 'PH-DRG')
  , (903, 'Warning', NULL, 0, N'Outpatient (LOS 2 to 24 hours): MDC 28, outside the Philippine DRGs, not paid', 'PH-DRG')
  , (904, 'Warning', NULL, 1, N'Primary diagnosis sits in more than one MDC for this sex; lowest MDC used', 'PH-DRG')
  , (905, 'Warning', NULL, 0, N'Procedure extension code invalid, defaulted to the 5-digit code (manual 2.2.1 3.b.v)', 'PH-DRG')
  , (909, 'Error', NULL, 0, N'No active rule version for the discharge date', 'PH-DRG')
  , (910, 'Error', NULL, 1, N'No flowchart rule matched', 'PH-DRG')
  , (911, 'Error', NULL, 0, N'Claim is not a JSON object', 'PH-DRG')
) AS source (Code, MessageType, Drg, NeedsReview, Description, Source)
    ON target.Code = source.Code
WHEN MATCHED AND (target.MessageType <> source.MessageType OR ISNULL(target.Drg, '') <> ISNULL(source.Drg, '')
        OR target.NeedsReview <> source.NeedsReview OR target.Description <> source.Description OR target.Source <> source.Source) THEN
    UPDATE SET MessageType = source.MessageType
      , Drg = source.Drg
      , NeedsReview = source.NeedsReview
      , Description = source.Description
      , Source = source.Source
WHEN NOT MATCHED BY TARGET THEN
    INSERT (Code, MessageType, Drg, NeedsReview, Description, Source)
    VALUES (source.Code, source.MessageType, source.Drg, source.NeedsReview, source.Description, source.Source)
WHEN NOT MATCHED BY SOURCE THEN
    DELETE
;
GO

--=====================================================================================================
--                                          drg DischargeType
--=====================================================================================================
-- Purpose:  Claim disposition (the CF2 / CF5 choices) to the discharge type number the Annex B
--           flowcharts test. The charts only test 4 (transferred) and 8 / 9 (died, always together),
--           so only TRANSFERRED and EXPIRED change a result.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.DischargeType') IS NULL
CREATE TABLE drg.DischargeType (
    Disposition         VARCHAR(20)                     NOT NULL
  , DischType           CHAR(1)                         NOT NULL
  , CONSTRAINT PK_DischargeType         PRIMARY KEY CLUSTERED (Disposition)
)
GO

MERGE drg.DischargeType AS target
USING (VALUES
    ('IMPROVED', '1')
  , ('RECOVERED', '1')
  , ('HAMA', '2')
  , ('ABSCONDED', '3')
  , ('TRANSFERRED', '4')
  , ('EXPIRED', '9')
) AS source (Disposition, DischType)
    ON target.Disposition = source.Disposition
WHEN MATCHED AND target.DischType <> source.DischType THEN
    UPDATE SET DischType = source.DischType
WHEN NOT MATCHED BY TARGET THEN
    INSERT (Disposition, DischType) VALUES (source.Disposition, source.DischType)
WHEN NOT MATCHED BY SOURCE THEN
    DELETE
;
GO

--=====================================================================================================
--                                          drg ObstetricCode
--=====================================================================================================
-- Purpose:  Code groups for the unacceptable obstetric combination (manual 2.3 rule 3, pages 25-26),
--           ICD-10 without dots, CodeFrom <= code <= CodeTo:
--             DeliveryDx  O60-O84            NoDeliveryPdx  abortion O00-O08, false labour O47,
--             VaginalDx   O80.0-O80.1, O80.8-O81.5, O83.0-O83.2, O84.0-O84.1      antenatal Z34-Z36,
--             CesareanDx  O82.0-O82.2, O82.8-O82.9, O84.2                         postpartum Z39
--             VaginalRvs  59409, 59411       CesareanRvs  59513, 59514, 59525, 59620
--           Unacceptable = a delivery code with a no-delivery PDx, a vaginal delivery RVS without a
--           vaginal delivery code, or a cesarean RVS without a cesarean delivery code.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ObstetricCode') IS NULL
CREATE TABLE drg.ObstetricCode (
    CodeGroup           VARCHAR(20)                     NOT NULL
  , CodeFrom            VARCHAR(10)                     NOT NULL
  , CodeTo              VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_ObstetricCode         PRIMARY KEY CLUSTERED (CodeGroup, CodeFrom)
  , CONSTRAINT CK_ObstetricCode_Group   CHECK (CodeGroup IN ('DeliveryDx', 'NoDeliveryPdx', 'VaginalDx', 'CesareanDx', 'VaginalRvs', 'CesareanRvs'))
)
GO

MERGE drg.ObstetricCode AS target
USING (VALUES
    ('DeliveryDx', 'O60', 'O84Z')
  , ('NoDeliveryPdx', 'O00', 'O08Z')
  , ('NoDeliveryPdx', 'O47', 'O47Z')
  , ('NoDeliveryPdx', 'Z34', 'Z36Z')
  , ('NoDeliveryPdx', 'Z39', 'Z39Z')
  , ('VaginalDx', 'O800', 'O801Z')
  , ('VaginalDx', 'O808', 'O815Z')
  , ('VaginalDx', 'O830', 'O832Z')
  , ('VaginalDx', 'O840', 'O841Z')
  , ('CesareanDx', 'O820', 'O822Z')
  , ('CesareanDx', 'O828', 'O829Z')
  , ('CesareanDx', 'O842', 'O842Z')
  , ('VaginalRvs', '59409', '59409')
  , ('VaginalRvs', '59411', '59411')
  , ('CesareanRvs', '59513', '59513')
  , ('CesareanRvs', '59514', '59514')
  , ('CesareanRvs', '59525', '59525')
  , ('CesareanRvs', '59620', '59620')
) AS source (CodeGroup, CodeFrom, CodeTo)
    ON target.CodeGroup = source.CodeGroup
        AND target.CodeFrom = source.CodeFrom
WHEN MATCHED AND target.CodeTo <> source.CodeTo THEN
    UPDATE SET CodeTo = source.CodeTo
WHEN NOT MATCHED BY TARGET THEN
    INSERT (CodeGroup, CodeFrom, CodeTo) VALUES (source.CodeGroup, source.CodeFrom, source.CodeTo)
WHEN NOT MATCHED BY SOURCE THEN
    DELETE
;
GO
