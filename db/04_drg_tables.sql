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

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ProcedureMap_Icd9' AND object_id = OBJECT_ID('drg.ProcedureMap'))
    CREATE INDEX IX_ProcedureMap_Icd9 ON drg.ProcedureMap (ID_RuleVersion, Icd9)
GO
