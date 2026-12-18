--=====================================================================================================
--                                        pipeline RuleVersion
--=====================================================================================================
-- Purpose:  One row per PhilHealth release loaded (Annex B + Annex C + the flowchart rules typed from
--           Annex B + the reviewed Annex C B3 ICD-9 fixes). Only Active versions are used for grouping;
--           claims use the version in force on their discharge date.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
-- 2026-12-17  Jay Jorney Pua          Added FlowRulesSha256: a change to data\flow_rules.csv is a new version.
-- 2026-12-18  Jay Jorney Pua          Added Icd9FixSha256: a change to data\icd9_b3_fix.csv is a new version.
--=====================================================================================================
IF OBJECT_ID('pipeline.RuleVersion') IS NULL
CREATE TABLE pipeline.RuleVersion (
    ID                  INT                             NOT NULL
  , Status              VARCHAR(20)                     NOT NULL    CONSTRAINT DF_RuleVersion_Status        DEFAULT ('Loading')
  , EffectiveFrom       DATE                            NOT NULL
  , AnnexBSha256        CHAR(64)                        NOT NULL
  , AnnexCSha256        CHAR(64)                        NOT NULL
  , FlowRulesSha256     CHAR(64)                        NOT NULL    CONSTRAINT DF_RuleVersion_FlowRulesSha256 DEFAULT ('')
  , Icd9FixSha256       CHAR(64)                        NOT NULL    CONSTRAINT DF_RuleVersion_Icd9FixSha256 DEFAULT ('')
  , CreatedDate         DATETIME2(3)                    NOT NULL    CONSTRAINT DF_RuleVersion_CreatedDate   DEFAULT (SYSUTCDATETIME())
  , StatusDate          DATETIME2(3)                    NOT NULL    CONSTRAINT DF_RuleVersion_StatusDate    DEFAULT (SYSUTCDATETIME())
  , Note                NVARCHAR(400)                   NULL
  , CONSTRAINT PK_RuleVersion             PRIMARY KEY CLUSTERED (ID)
  , CONSTRAINT CK_RuleVersion_Status      CHECK (Status IN ('Loading', 'Loaded', 'Built', 'Active', 'Failed', 'Retired'))
)
GO

-- databases deployed before FlowRulesSha256 existed
IF COL_LENGTH('pipeline.RuleVersion', 'FlowRulesSha256') IS NULL
    ALTER TABLE pipeline.RuleVersion ADD FlowRulesSha256 CHAR(64) NOT NULL CONSTRAINT DF_RuleVersion_FlowRulesSha256 DEFAULT ('')
GO

-- databases deployed before Icd9FixSha256 existed
IF COL_LENGTH('pipeline.RuleVersion', 'Icd9FixSha256') IS NULL
    ALTER TABLE pipeline.RuleVersion ADD Icd9FixSha256 CHAR(64) NOT NULL CONSTRAINT DF_RuleVersion_Icd9FixSha256 DEFAULT ('')
GO

--=====================================================================================================
--                                        pipeline Run
--=====================================================================================================
-- Purpose:  One row per pipeline run, with its status and the error message if it failed.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('pipeline.Run') IS NULL
CREATE TABLE pipeline.Run (
    ID                  BIGINT          IDENTITY(1, 1)  NOT NULL
  , StartedDate         DATETIME2(3)                    NOT NULL    CONSTRAINT DF_Run_StartedDate           DEFAULT (SYSUTCDATETIME())
  , FinishedDate        DATETIME2(3)                    NULL
  , Status              VARCHAR(20)                     NOT NULL    CONSTRAINT DF_Run_Status                DEFAULT ('Running')
  , ID_RuleVersion      INT                             NULL
  , ErrorMessage        NVARCHAR(4000)                  NULL
  , CONSTRAINT PK_Run                     PRIMARY KEY CLUSTERED (ID)
  , CONSTRAINT FK_Run_RuleVersion         FOREIGN KEY (ID_RuleVersion) REFERENCES pipeline.RuleVersion (ID)
  , CONSTRAINT CK_Run_Status              CHECK (Status IN ('Running', 'Succeeded', 'NoChange', 'Failed'))
)
GO

--=====================================================================================================
--                                        pipeline RunStep
--=====================================================================================================
-- Purpose:  Row count and duration for each step of each run, so a slow or failing step is visible.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('pipeline.RunStep') IS NULL
CREATE TABLE pipeline.RunStep (
    ID                  BIGINT          IDENTITY(1, 1)  NOT NULL
  , ID_Run              BIGINT                          NOT NULL
  , StepName            VARCHAR(50)                     NOT NULL
  , Status              VARCHAR(20)                     NOT NULL    CONSTRAINT DF_RunStep_Status            DEFAULT ('Running')
  , RowsProcessed       INT                             NULL
  , StartedDate         DATETIME2(3)                    NOT NULL    CONSTRAINT DF_RunStep_StartedDate       DEFAULT (SYSUTCDATETIME())
  , FinishedDate        DATETIME2(3)                    NULL
  , CONSTRAINT PK_RunStep                 PRIMARY KEY CLUSTERED (ID)
  , CONSTRAINT FK_RunStep_Run             FOREIGN KEY (ID_Run) REFERENCES pipeline.Run (ID)
  , CONSTRAINT CK_RunStep_Status          CHECK (Status IN ('Running', 'Succeeded', 'Failed'))
)
GO
