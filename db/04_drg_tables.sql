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
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('drg.ConditionType') IS NULL
CREATE TABLE drg.ConditionType (
    ConditionType       VARCHAR(30)                     NOT NULL
  , ArgKind             VARCHAR(10)                     NOT NULL
  , CodeSource          VARCHAR(10)                     NULL
  , SourceMissing       BIT                             NOT NULL
  , Description         NVARCHAR(200)                   NOT NULL
  , CONSTRAINT PK_ConditionType         PRIMARY KEY CLUSTERED (ConditionType)
  , CONSTRAINT CK_ConditionType_ArgKind CHECK (ArgKind IN ('None', 'Number', 'Codes', 'CountCodes'))
  , CONSTRAINT CK_ConditionType_CodeSource CHECK (CodeSource IN ('DxPdc', 'DxAx', 'ProcPdc', 'ProcAx'))
)
GO

MERGE drg.ConditionType AS t
USING (VALUES
    ('LosHours', 'Number', NULL, 0, N'length of stay in hours')
  , ('LosDays', 'Number', NULL, 0, N'length of stay in days')
  , ('Age', 'Number', NULL, 0, N'age in years')
  , ('AgeDays', 'Number', NULL, 0, N'age in days')
  , ('AdmWtG', 'Number', NULL, 0, N'admission weight in grams')
  , ('MdcProcOrLevel', 'Number', NULL, 1, N'highest OR procedure level of a procedure in this MDC')
  , ('DxTraumaSites', 'Number', NULL, 0, N'distinct significant trauma body sites (1-8) over PDx and SDx')
  , ('ProcTraumaSites', 'Number', NULL, 1, N'distinct significant trauma procedure sites (A-J)')
  , ('PdxPdc', 'Codes', 'DxPdc', 0, N'PDx is in the PDC')
  , ('DxPdc', 'Codes', 'DxPdc', 0, N'PDx or an SDx is in the PDC')
  , ('PdxMdc', 'Codes', NULL, 0, N'MDC of the PDx')
  , ('PdxAx', 'Codes', 'DxAx', 0, N'PDx has the AX')
  , ('SdxAx', 'Codes', 'DxAx', 0, N'an SDx has the AX')
  , ('DxAx', 'Codes', 'DxAx', 0, N'PDx or an SDx has the AX')
  , ('ProcPdc', 'Codes', 'ProcPdc', 0, N'a procedure is in the PDC')
  , ('ProcAx', 'Codes', 'ProcAx', 0, N'a procedure has the AX')
  , ('ProcSite', 'Codes', NULL, 1, N'a trauma procedure is in the site (A-J)')
  , ('DischType', 'Codes', NULL, 0, N'discharge type (4 = transferred, 8 and 9 = died)')
  , ('SdxAxCount', 'CountCodes', 'DxAx', 0, N'number of SDx with the AX')
  , ('DxAxCount', 'CountCodes', 'DxAx', 0, N'number of diagnoses (PDx and SDx) with the AX')
  , ('ProcAxCount', 'CountCodes', 'ProcAx', 0, N'number of procedures with the AX')
  , ('AnyOrProc', 'None', NULL, 0, N'any OR procedure')
  , ('NoAdmWt', 'None', NULL, 0, N'admission weight not given')
  , ('PdxTrauma', 'None', NULL, 0, N'PDx is a trauma code (MDC 24 site table)')
  , ('UnacceptableObCombination', 'None', NULL, 0, N'obstetric codes that may not be combined (manual 2.3 rule 3)')
  , ('Else', 'None', NULL, 0, N'always true: last row of a section')
) AS s (ConditionType, ArgKind, CodeSource, SourceMissing, Description)
    ON t.ConditionType = s.ConditionType
WHEN MATCHED AND (t.ArgKind <> s.ArgKind OR ISNULL(t.CodeSource, '') <> ISNULL(s.CodeSource, '')
        OR t.SourceMissing <> s.SourceMissing OR t.Description <> s.Description) THEN
    UPDATE SET ArgKind = s.ArgKind
      , CodeSource = s.CodeSource
      , SourceMissing = s.SourceMissing
      , Description = s.Description
WHEN NOT MATCHED BY TARGET THEN
    INSERT (ConditionType, ArgKind, CodeSource, SourceMissing, Description)
    VALUES (s.ConditionType, s.ArgKind, s.CodeSource, s.SourceMissing, s.Description)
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
