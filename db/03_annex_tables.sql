--=====================================================================================================
--                                           annex SourceFile
--=====================================================================================================
-- Purpose:  One row per source file used by a rule version: name, URL, sha256, size, publish month.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
-- 2026-12-17  Jay Jorney Pua          Added source key flow_rules.
-- 2026-12-18  Jay Jorney Pua          Added source key icd9_fix.
--=====================================================================================================
IF OBJECT_ID('annex.SourceFile') IS NULL
CREATE TABLE annex.SourceFile (
    ID_RuleVersion      INT                             NOT NULL
  , SourceKey           VARCHAR(20)                     NOT NULL
  , FileName            NVARCHAR(260)                   NOT NULL
  , SourceUrl           NVARCHAR(1000)                  NULL
  , FileSha256          CHAR(64)                        NOT NULL
  , FileBytes           BIGINT                          NOT NULL
  , PublishedDate       DATE                            NULL
  , CONSTRAINT PK_SourceFile              PRIMARY KEY CLUSTERED (ID_RuleVersion, SourceKey)
  , CONSTRAINT FK_SourceFile_RuleVersion  FOREIGN KEY (ID_RuleVersion) REFERENCES pipeline.RuleVersion (ID)
  , CONSTRAINT CK_SourceFile_SourceKey    CHECK (SourceKey IN ('annex_b', 'annex_c', 'manual', 'flow_rules', 'icd9_fix'))
)
GO

-- databases deployed before flow_rules / icd9_fix existed
IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_SourceFile_SourceKey' AND definition NOT LIKE '%icd9_fix%')
    ALTER TABLE annex.SourceFile DROP CONSTRAINT CK_SourceFile_SourceKey
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_SourceFile_SourceKey')
    ALTER TABLE annex.SourceFile ADD CONSTRAINT CK_SourceFile_SourceKey CHECK (SourceKey IN ('annex_b', 'annex_c', 'manual', 'flow_rules', 'icd9_fix'))
GO

--=====================================================================================================
--                                            annex B_PdxPdc
--=====================================================================================================
-- Purpose:  Annex B PDF: diagnosis (ICD-10) to PDC per MDC, from the MDC nn ASSIGNMENT OF ICD-10 CODES
--           tables.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.B_PdxPdc') IS NULL
CREATE TABLE annex.B_PdxPdc (
    ID_RuleVersion      INT                             NOT NULL
  , Mdc                 VARCHAR(5)                      NOT NULL
  , Icd10               VARCHAR(20)                     NOT NULL
  , Pdc                 VARCHAR(10)                     NOT NULL
  , PdfPage             INT                             NOT NULL
  , CONSTRAINT PK_B_PdxPdc                PRIMARY KEY CLUSTERED (ID_RuleVersion, Mdc, Icd10)
)
GO

--=====================================================================================================
--                                          annex B_TraumaSite
--=====================================================================================================
-- Purpose:  Annex B PDF, MDC 24 table 'Code Site Desc': trauma diagnosis (ICD-10) to body site
--           1-8 (0 = trauma, not significant). Used by the multiple trauma rule.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.B_TraumaSite') IS NULL
CREATE TABLE annex.B_TraumaSite (
    ID_RuleVersion      INT                             NOT NULL
  , Icd10               VARCHAR(20)                     NOT NULL
  , Site                VARCHAR(5)                      NOT NULL
  , PdfPage             INT                             NOT NULL
  , CONSTRAINT PK_B_TraumaSite          PRIMARY KEY CLUSTERED (ID_RuleVersion, Icd10)
)
GO

--=====================================================================================================
--                                              annex C_A1
--=====================================================================================================
-- Purpose:  Annex C A1: acceptable diagnoses (ICD-10), PDx flag, sex, ages, MDC. Raw text, exactly as
--           in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_A1') IS NULL
CREATE TABLE annex.C_A1 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Icd10               VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , AcceptablePdx       VARCHAR(50)                     NULL
  , ApplicableSex       VARCHAR(50)                     NULL
  , MinAge              VARCHAR(50)                     NULL
  , MaxAge              VARCHAR(50)                     NULL
  , MinAgeDays          VARCHAR(50)                     NULL
  , Mdc                 VARCHAR(50)                     NULL
  , MdcName             NVARCHAR(400)                   NULL
  , CONSTRAINT PK_C_A1                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_A2
--=====================================================================================================
-- Purpose:  Annex C A2: RVS procedure codes and their ICD-9-CM codes (comma list). Raw text, exactly
--           as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_A2') IS NULL
CREATE TABLE annex.C_A2 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , RvsCode             VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , Icd9Codes           VARCHAR(400)                    NULL
  , ValidSex            VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_A2                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_A3
--=====================================================================================================
-- Purpose:  Annex C A3: grouper error codes. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_A3') IS NULL
CREATE TABLE annex.C_A3 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Code                VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , Solution            NVARCHAR(4000)                  NULL
  , CONSTRAINT PK_C_A3                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_A4
--=====================================================================================================
-- Purpose:  Annex C A4: dagger-asterisk pairs. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_A4') IS NULL
CREATE TABLE annex.C_A4 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Dagger              VARCHAR(50)                     NULL
  , Asterisk            VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_A4                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_B1
--=====================================================================================================
-- Purpose:  Annex C B1: ICD-9-CM procedure to MDC and PDC with hierarchy score. Raw text, exactly as
--           in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_B1') IS NULL
CREATE TABLE annex.C_B1 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Icd9                VARCHAR(50)                     NULL
  , Mdc                 VARCHAR(50)                     NULL
  , Pdc                 VARCHAR(50)                     NULL
  , HierarchyScore      VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_B1                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_B2
--=====================================================================================================
-- Purpose:  Annex C B2: diagnosis auxiliary clusters. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_B2') IS NULL
CREATE TABLE annex.C_B2 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Icd10               VARCHAR(50)                     NULL
  , MedicalAx           VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , CONSTRAINT PK_C_B2                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_B3
--=====================================================================================================
-- Purpose:  Annex C B3: procedure auxiliary clusters. Icd9Raw kept as in the file (Excel dropped
--           leading zeros). Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_B3') IS NULL
CREATE TABLE annex.C_B3 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Icd9Raw             VARCHAR(50)                     NULL
  , ProcedureAx         VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , CONSTRAINT PK_C_B3                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_C1
--=====================================================================================================
-- Purpose:  Annex C C1: CC exclusion list (CC code, PDx that cancels it). Raw text, exactly as in the
--           file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_C1') IS NULL
CREATE TABLE annex.C_C1 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , CcCode              VARCHAR(50)                     NULL
  , PdxExcluded         VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_C1                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_C2
--=====================================================================================================
-- Purpose:  Annex C C2: CC row table. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_C2') IS NULL
CREATE TABLE annex.C_C2 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , CcCode              VARCHAR(50)                     NULL
  , CcRow               VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_C2                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_C3
--=====================================================================================================
-- Purpose:  Annex C C3: DC column table. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_C3') IS NULL
CREATE TABLE annex.C_C3 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Dc                  VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , DcColumn            VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_C3                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_C4
--=====================================================================================================
-- Purpose:  Annex C C4: CCL matrix, 10 DC columns of digits per cell. Raw text, exactly as in the
--           file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_C4') IS NULL
CREATE TABLE annex.C_C4 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , CcRow               VARCHAR(50)                     NULL
  , Col01               VARCHAR(50)                     NULL
  , Col02               VARCHAR(50)                     NULL
  , Col03               VARCHAR(50)                     NULL
  , Col04               VARCHAR(50)                     NULL
  , Col05               VARCHAR(50)                     NULL
  , Col06               VARCHAR(50)                     NULL
  , Col07               VARCHAR(50)                     NULL
  , Col08               VARCHAR(50)                     NULL
  , Col09               VARCHAR(50)                     NULL
  , Col10               VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_C4                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_C5
--=====================================================================================================
-- Purpose:  Annex C C5: CCL combination to PCCL table. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_C5') IS NULL
CREATE TABLE annex.C_C5 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Pccl                VARCHAR(50)                     NULL
  , Ccl1                VARCHAR(50)                     NULL
  , Ccl2                VARCHAR(50)                     NULL
  , Ccl3                VARCHAR(50)                     NULL
  , Ccl4                VARCHAR(50)                     NULL
  , Ccl5                VARCHAR(50)                     NULL
  , Ccl6                VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_C5                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                              annex C_D1
--=====================================================================================================
-- Purpose:  Annex C D1: DRG list. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_D1') IS NULL
CREATE TABLE annex.C_D1 (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Drg                 VARCHAR(50)                     NULL
  , DrgName             NVARCHAR(4000)                  NULL
  , DrgType             VARCHAR(50)                     NULL
  , Dc                  VARCHAR(50)                     NULL
  , Mdc                 VARCHAR(50)                     NULL
  , CONSTRAINT PK_C_D1                  PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO

--=====================================================================================================
--                                            annex C_Combi
--=====================================================================================================
-- Purpose:  Annex C COMBI: combination procedure codes. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.C_Combi') IS NULL
CREATE TABLE annex.C_Combi (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , CombiCode           VARCHAR(50)                     NULL
  , Code1               VARCHAR(50)                     NULL
  , Code1Description    NVARCHAR(4000)                  NULL
  , Code2               VARCHAR(50)                     NULL
  , Code2Description    NVARCHAR(4000)                  NULL
  , CONSTRAINT PK_C_Combi               PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO


--=====================================================================================================
--                                            annex FlowRule
--=====================================================================================================
-- Purpose:  data\flow_rules.csv: the Annex B flowcharts (published only as pictures) typed in once, one
--           row per branch. Raw text, exactly as in the file.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.FlowRule') IS NULL
CREATE TABLE annex.FlowRule (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Mdc                 VARCHAR(50)                     NULL
  , Seq                 VARCHAR(50)                     NULL
  , Section             VARCHAR(50)                     NULL
  , Conditions          NVARCHAR(1000)                  NULL
  , ResultType          VARCHAR(50)                     NULL
  , Result              VARCHAR(50)                     NULL
  , SourcePage          VARCHAR(50)                     NULL
  , Note                NVARCHAR(1000)                  NULL
  , CONSTRAINT PK_FlowRule              PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO


--=====================================================================================================
--                                            annex B3Icd9Fix
--=====================================================================================================
-- Purpose:  data\icd9_b3_fix.csv: the true ICD-9-CM code of every Annex C B3 row whose leading zeros
--           Excel may have dropped ('741' = 74.1 or 07.41), resolved by tools\make_icd9_fix.py against
--           the CMS ICD-9-CM v32 descriptions and reviewed. Raw text, exactly as in the file.
-- History:
-- 2026-12-18  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('annex.B3Icd9Fix') IS NULL
CREATE TABLE annex.B3Icd9Fix (
    ID_RuleVersion      INT                             NOT NULL
  , RowNum              INT                             NOT NULL
  , Icd9Raw             VARCHAR(50)                     NULL
  , ProcedureAx         VARCHAR(50)                     NULL
  , Description         NVARCHAR(4000)                  NULL
  , Icd9                VARCHAR(50)                     NULL
  , Method              VARCHAR(50)                     NULL
  , CmsDescription      NVARCHAR(400)                   NULL
  , Note                NVARCHAR(1000)                  NULL
  , CONSTRAINT PK_B3Icd9Fix             PRIMARY KEY CLUSTERED (ID_RuleVersion, RowNum)
)
GO
