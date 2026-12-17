--=====================================================================================================
--                                        test CheckResult
--=====================================================================================================
-- Purpose:  Result of every data quality check and official manual value per rule version. An Error
--           with FailedRows > 0 blocks activation; a Warning is reported only.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the table.
--=====================================================================================================
IF OBJECT_ID('test.CheckResult') IS NULL
CREATE TABLE test.CheckResult (
    ID_RuleVersion      INT                             NOT NULL
  , CheckName           VARCHAR(100)                    NOT NULL
  , Severity            VARCHAR(10)                     NOT NULL
  , FailedRows          INT                             NOT NULL
  , Detail              NVARCHAR(1000)                  NULL
  , CheckedDate         DATETIME2(3)                    NOT NULL    CONSTRAINT DF_CheckResult_CheckedDate   DEFAULT (SYSUTCDATETIME())
  , CONSTRAINT PK_CheckResult             PRIMARY KEY CLUSTERED (ID_RuleVersion, CheckName)
  , CONSTRAINT CK_CheckResult_Severity    CHECK (Severity IN ('Error', 'Warning'))
)
GO

--=====================================================================================================
--                                        test GrouperCase
--=====================================================================================================
-- Purpose:  Official worked examples from the PH-DRG Implementation Manual (May 2026): claim in,
--           expected MDC / PDC / DC / PCCL / DRG out. NULL expected value = not stated, not checked.
--           Used by the grouper tests once the grouper exists.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the tables.
--=====================================================================================================
IF OBJECT_ID('test.GrouperCase') IS NULL
CREATE TABLE test.GrouperCase (
    ID                  VARCHAR(10)                     NOT NULL
  , Source              VARCHAR(100)                    NOT NULL
  , AgeYears            INT                             NULL
  , Sex                 CHAR(1)                         NULL
  , LosDays             INT                             NULL
  , LosHours            INT                             NULL
  , DischargeType       VARCHAR(30)                     NULL
  , Pdx                 VARCHAR(10)                     NOT NULL
  , ExpectedPdxAfterSubstitution VARCHAR(10)            NULL
  , ExpectedMdc         CHAR(2)                         NULL
  , ExpectedPdc         VARCHAR(6)                      NULL
  , ExpectedDc          CHAR(4)                         NULL
  , ExpectedPccl        TINYINT                         NULL
  , ExpectedDrg         CHAR(5)                         NULL
  , AssumptionNote      VARCHAR(300)                    NULL
  , CONSTRAINT PK_GrouperCase             PRIMARY KEY CLUSTERED (ID)
)
GO

IF OBJECT_ID('test.GrouperCaseSdx') IS NULL
CREATE TABLE test.GrouperCaseSdx (
    ID_GrouperCase      VARCHAR(10)                     NOT NULL
  , Seq                 TINYINT                         NOT NULL
  , Sdx                 VARCHAR(10)                     NOT NULL
  , CONSTRAINT PK_GrouperCaseSdx          PRIMARY KEY CLUSTERED (ID_GrouperCase, Seq)
  , CONSTRAINT FK_GrouperCaseSdx_Case     FOREIGN KEY (ID_GrouperCase) REFERENCES test.GrouperCase (ID)
)
GO

IF OBJECT_ID('test.GrouperCaseProc') IS NULL
CREATE TABLE test.GrouperCaseProc (
    ID_GrouperCase      VARCHAR(10)                     NOT NULL
  , Seq                 TINYINT                         NOT NULL
  , RvsCode             VARCHAR(10)                     NOT NULL
  , Laterality          CHAR(1)                         NULL
  , CONSTRAINT PK_GrouperCaseProc         PRIMARY KEY CLUSTERED (ID_GrouperCase, Seq)
  , CONSTRAINT FK_GrouperCaseProc_Case    FOREIGN KEY (ID_GrouperCase) REFERENCES test.GrouperCase (ID)
)
GO
