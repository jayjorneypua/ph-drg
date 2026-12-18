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
-- Purpose:  Grouper test cases: claim in, expected result out. NULL expected value = not checked.
--           Source 'Manual ...' = official worked examples from the PH-DRG Implementation Manual.
--           Source 'Condition ...' = one case per flowchart condition type (drg.ConditionType),
--           designed on the PhilHealth files so it lands on the rule named in ExpectedRuleMdc /
--           ExpectedRuleSeq (that rule must be on the rule path).
--           Age: AgeYears, or AgeDays for newborns. AdmWtG = admission weight in grams.
--           ExpectedMessage = a message code that must be returned (901 open rule, 903 outpatient).
--           ExpectedNeedsReview = the NeedsReview flag the claim must get.
--           GrouperCaseProc.Code = RVS code, or ICD-9-CM with a dot (manual 2.3).
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the tables.
-- 2026-12-18  Jay Jorney Pua          Added AgeDays, AdmWtG, Covers and the expected rule, message and
--                                     NeedsReview columns; renamed GrouperCaseProc.RvsCode to Code.
--=====================================================================================================
IF OBJECT_ID('test.GrouperCase') IS NULL
CREATE TABLE test.GrouperCase (
    ID                  VARCHAR(10)                     NOT NULL
  , Source              VARCHAR(100)                    NOT NULL
  , Covers              VARCHAR(100)                    NULL
  , AgeYears            INT                             NULL
  , AgeDays             INT                             NULL
  , AdmWtG              INT                             NULL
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
  , ExpectedRuleMdc     CHAR(2)                         NULL
  , ExpectedRuleSeq     INT                             NULL
  , ExpectedMessage     SMALLINT                        NULL
  , ExpectedNeedsReview BIT                             NULL
  , AssumptionNote      VARCHAR(300)                    NULL
  , CONSTRAINT PK_GrouperCase             PRIMARY KEY CLUSTERED (ID)
  , CONSTRAINT CK_GrouperCase_Age         CHECK (AgeYears IS NOT NULL OR AgeDays IS NOT NULL)
  , CONSTRAINT CK_GrouperCase_Rule        CHECK ((ExpectedRuleMdc IS NULL AND ExpectedRuleSeq IS NULL)
                                              OR (ExpectedRuleMdc IS NOT NULL AND ExpectedRuleSeq IS NOT NULL))
)
GO

-- databases deployed before 2026-12-18 (test data is reloaded by 50_test_case_data.sql)
IF COL_LENGTH('test.GrouperCase', 'Covers') IS NULL BEGIN
    ALTER TABLE test.GrouperCase ADD Covers VARCHAR(100) NULL
      , AgeDays INT NULL
      , AdmWtG INT NULL
      , ExpectedRuleMdc CHAR(2) NULL
      , ExpectedRuleSeq INT NULL
      , ExpectedMessage SMALLINT NULL
      , ExpectedNeedsReview BIT NULL
END
GO

IF OBJECT_ID('test.CK_GrouperCase_Age') IS NULL
    ALTER TABLE test.GrouperCase ADD CONSTRAINT CK_GrouperCase_Age CHECK (AgeYears IS NOT NULL OR AgeDays IS NOT NULL)
IF OBJECT_ID('test.CK_GrouperCase_Rule') IS NULL
    ALTER TABLE test.GrouperCase ADD CONSTRAINT CK_GrouperCase_Rule CHECK ((ExpectedRuleMdc IS NULL AND ExpectedRuleSeq IS NULL)
                                                                       OR (ExpectedRuleMdc IS NOT NULL AND ExpectedRuleSeq IS NOT NULL))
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
  , Code                VARCHAR(10)                     NOT NULL
  , Laterality          CHAR(1)                         NULL
  , CONSTRAINT PK_GrouperCaseProc         PRIMARY KEY CLUSTERED (ID_GrouperCase, Seq)
  , CONSTRAINT FK_GrouperCaseProc_Case    FOREIGN KEY (ID_GrouperCase) REFERENCES test.GrouperCase (ID)
)
GO

IF COL_LENGTH('test.GrouperCaseProc', 'RvsCode') IS NOT NULL
    EXEC sp_rename 'test.GrouperCaseProc.RvsCode', 'Code', 'COLUMN'
GO
