--=====================================================================================================
--                                        pipeline spRun_Start
--=====================================================================================================
-- Purpose:  Opens a pipeline run and returns its id. Every step logs against this id.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRun_Start
AS BEGIN
    SET NOCOUNT ON

    INSERT INTO pipeline.Run DEFAULT VALUES

    SELECT CAST(SCOPE_IDENTITY() AS BIGINT) AS ID_Run
END
GO

--=====================================================================================================
--                                        pipeline spRun_Finish
--=====================================================================================================
-- Purpose:  Closes a run with Succeeded, NoChange or Failed, the rule version it worked on and the
--           error message if any. Also closes any step left Running as Failed.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRun_Finish
    @ID_Run             BIGINT
  , @Status             VARCHAR(20)
  , @ID_RuleVersion     INT             = NULL
  , @ErrorMessage       NVARCHAR(4000)  = NULL
AS BEGIN
    SET NOCOUNT ON

    UPDATE pipeline.RunStep
    SET Status = 'Failed'
      , FinishedDate = SYSUTCDATETIME()
    WHERE ID_Run = @ID_Run
        AND Status = 'Running'

    UPDATE pipeline.Run
    SET Status = @Status
      , ID_RuleVersion = @ID_RuleVersion
      , ErrorMessage = @ErrorMessage
      , FinishedDate = SYSUTCDATETIME()
    WHERE ID = @ID_Run
END
GO

--=====================================================================================================
--                                        pipeline spRunStep_Start
--=====================================================================================================
-- Purpose:  Logs the start of one pipeline step and returns its id.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRunStep_Start
    @ID_Run             BIGINT
  , @StepName           VARCHAR(50)
AS BEGIN
    SET NOCOUNT ON

    INSERT INTO pipeline.RunStep (ID_Run, StepName)
    VALUES (@ID_Run, @StepName)

    SELECT CAST(SCOPE_IDENTITY() AS BIGINT) AS ID_RunStep
END
GO

--=====================================================================================================
--                                        pipeline spRunStep_Finish
--=====================================================================================================
-- Purpose:  Closes one step with its status and the number of rows it processed.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRunStep_Finish
    @ID_RunStep         BIGINT
  , @Status             VARCHAR(20)
  , @RowsProcessed      INT             = NULL
AS BEGIN
    SET NOCOUNT ON

    UPDATE pipeline.RunStep
    SET Status = @Status
      , RowsProcessed = @RowsProcessed
      , FinishedDate = SYSUTCDATETIME()
    WHERE ID = @ID_RunStep
END
GO

--=====================================================================================================
--                                        pipeline spRuleVersion_Create
--=====================================================================================================
-- Purpose:  Decides what a run does with the files it found (Annex B, Annex C, flow rules):
--             NoChange  same files as an Active or Retired version (and not forced)
--             Reload    same files as a version that never got Active (earlier run failed)
--             New       new files, or forced: a new version, so the Active one keeps serving meanwhile
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
-- 2026-12-17  Jay Jorney Pua          Added @FlowRulesSha256.
-- 2026-12-18  Jay Jorney Pua          Added @Icd9FixSha256.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRuleVersion_Create
    @AnnexBSha256       CHAR(64)
  , @AnnexCSha256       CHAR(64)
  , @FlowRulesSha256    CHAR(64)
  , @Icd9FixSha256      CHAR(64)
  , @EffectiveFrom      DATE
  , @Force              BIT             = 0
AS BEGIN
    SET NOCOUNT ON
    SET XACT_ABORT ON

    DECLARE @ID INT
    DECLARE @Status VARCHAR(20)
    DECLARE @Action VARCHAR(20)

    BEGIN TRANSACTION

    SELECT TOP (1) @ID = ID
      , @Status = Status
    FROM pipeline.RuleVersion WITH (UPDLOCK, HOLDLOCK)
    WHERE AnnexBSha256 = @AnnexBSha256
        AND AnnexCSha256 = @AnnexCSha256
        AND FlowRulesSha256 = @FlowRulesSha256
        AND Icd9FixSha256 = @Icd9FixSha256
    ORDER BY ID DESC

    IF @ID IS NOT NULL AND @Status IN ('Active', 'Retired') AND @Force = 0
        SET @Action = 'NoChange'
    ELSE IF @ID IS NOT NULL AND @Status NOT IN ('Active', 'Retired')
    BEGIN
        SET @Action = 'Reload'

        UPDATE pipeline.RuleVersion
        SET Status = 'Loading'
          , EffectiveFrom = @EffectiveFrom
          , StatusDate = SYSUTCDATETIME()
          , Note = NULL
        WHERE ID = @ID
    END
    ELSE
    BEGIN
        SET @Action = 'New'

        SELECT @ID = ISNULL(MAX(ID), 0) + 1
        FROM pipeline.RuleVersion WITH (UPDLOCK, HOLDLOCK)

        INSERT INTO pipeline.RuleVersion (ID, EffectiveFrom, AnnexBSha256, AnnexCSha256, FlowRulesSha256, Icd9FixSha256)
        VALUES (@ID, @EffectiveFrom, @AnnexBSha256, @AnnexCSha256, @FlowRulesSha256, @Icd9FixSha256)
    END

    COMMIT TRANSACTION

    SELECT @ID AS ID_RuleVersion
      , @Action AS Action
      , @Status AS PreviousStatus
END
GO

--=====================================================================================================
--                                        pipeline spRuleVersion_SetStatus
--=====================================================================================================
-- Purpose:  Moves a version to Loaded or Failed (Built and Active have their own procedures).
--           Never touches an Active version.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRuleVersion_SetStatus
    @ID_RuleVersion     INT
  , @Status             VARCHAR(20)
  , @Note               NVARCHAR(400)   = NULL
AS BEGIN
    SET NOCOUNT ON

    IF @Status NOT IN ('Loaded', 'Failed')
    BEGIN
        ;THROW 50010, 'spRuleVersion_SetStatus only sets Loaded or Failed', 1
    END

    UPDATE pipeline.RuleVersion
    SET Status = @Status
      , Note = @Note
      , StatusDate = SYSUTCDATETIME()
    WHERE ID = @ID_RuleVersion
        AND Status NOT IN ('Active', 'Retired')
END
GO

--=====================================================================================================
--                                        pipeline spRuleVersion_Activate
--=====================================================================================================
-- Purpose:  Makes a Built version Active, only if no Error check failed. An older Active version with
--           the same effective date is Retired (superseded) in the same transaction.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRuleVersion_Activate
    @ID_RuleVersion     INT
AS BEGIN
    SET NOCOUNT ON
    SET XACT_ABORT ON

    IF NOT EXISTS (SELECT 1 FROM test.CheckResult WHERE ID_RuleVersion = @ID_RuleVersion)
    BEGIN
        ;THROW 50001, 'Checks have not been run for this version', 1
    END

    IF EXISTS (SELECT 1 FROM test.CheckResult WHERE ID_RuleVersion = @ID_RuleVersion AND Severity = 'Error' AND FailedRows > 0)
    BEGIN
        ;THROW 50002, 'Version has failed Error checks, not activated', 1
    END

    BEGIN TRANSACTION

    UPDATE pipeline.RuleVersion
    SET Status = 'Active'
      , StatusDate = SYSUTCDATETIME()
    WHERE ID = @ID_RuleVersion
        AND Status = 'Built'

    IF @@ROWCOUNT = 0
    BEGIN
        ;THROW 50003, 'Version is not in Built status', 1
    END

    UPDATE old
    SET Status = 'Retired'
      , StatusDate = SYSUTCDATETIME()
      , Note = CONCAT('Superseded by version ', @ID_RuleVersion)
    FROM pipeline.RuleVersion AS old
    JOIN pipeline.RuleVersion AS new ON new.ID = @ID_RuleVersion
    WHERE old.Status = 'Active'
        AND old.ID < @ID_RuleVersion
        AND old.EffectiveFrom = new.EffectiveFrom

    COMMIT TRANSACTION
END
GO

--=====================================================================================================
--                                        pipeline spRuleVersion_Retire
--=====================================================================================================
-- Purpose:  Rollback of a bad release: takes a version out of use with the reason.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRuleVersion_Retire
    @ID_RuleVersion     INT
  , @Reason             NVARCHAR(400)
AS BEGIN
    SET NOCOUNT ON

    UPDATE pipeline.RuleVersion
    SET Status = 'Retired'
      , StatusDate = SYSUTCDATETIME()
      , Note = @Reason
    WHERE ID = @ID_RuleVersion
END
GO

--=====================================================================================================
--                                        pipeline spRuleVersion_ChangeReport
--=====================================================================================================
-- Purpose:  What changed in a version vs the version before it: diagnosis to PDC rows, DRGs and
--           flowchart rules added, removed or changed. Empty for the first version.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
-- 2026-12-17  Jay Jorney Pua          Added flowchart rule changes.
--=====================================================================================================
CREATE OR ALTER PROCEDURE pipeline.spRuleVersion_ChangeReport
    @ID_RuleVersion     INT
AS BEGIN
    SET NOCOUNT ON

    DECLARE @ID_Previous INT =
    (
        SELECT MAX(ID)
        FROM pipeline.RuleVersion
        WHERE ID < @ID_RuleVersion
            AND Status IN ('Active', 'Retired')
    )

    ;WITH cur AS
    (
        SELECT Mdc, Icd10, Pdc FROM drg.DiagnosisPdc WHERE ID_RuleVersion = @ID_RuleVersion
    )
    , prev AS
    (
        SELECT Mdc, Icd10, Pdc FROM drg.DiagnosisPdc WHERE ID_RuleVersion = @ID_Previous
    )
    , pdc_changes AS
    (
        SELECT CASE WHEN prev.Icd10 IS NULL THEN 'Added' WHEN cur.Icd10 IS NULL THEN 'Removed' ELSE 'Changed' END AS ChangeType
        FROM cur
        FULL JOIN prev ON prev.Mdc = cur.Mdc AND prev.Icd10 = cur.Icd10
        WHERE prev.Icd10 IS NULL OR cur.Icd10 IS NULL OR prev.Pdc <> cur.Pdc
    )
    , cur_drg AS
    (
        SELECT Drg, Dc FROM drg.Drg WHERE ID_RuleVersion = @ID_RuleVersion
    )
    , prev_drg AS
    (
        SELECT Drg, Dc FROM drg.Drg WHERE ID_RuleVersion = @ID_Previous
    )
    , drg_changes AS
    (
        SELECT CASE WHEN p.Drg IS NULL THEN 'Added' WHEN c.Drg IS NULL THEN 'Removed' ELSE 'Changed' END AS ChangeType
        FROM cur_drg AS c
        FULL JOIN prev_drg AS p ON p.Drg = c.Drg
        WHERE p.Drg IS NULL OR c.Drg IS NULL OR p.Dc <> c.Dc
    )
    , cur_rule AS
    (
        SELECT Mdc, Seq, Section, Conditions, ResultType, Result FROM drg.FlowRule WHERE ID_RuleVersion = @ID_RuleVersion
    )
    , prev_rule AS
    (
        SELECT Mdc, Seq, Section, Conditions, ResultType, Result FROM drg.FlowRule WHERE ID_RuleVersion = @ID_Previous
    )
    , rule_changes AS
    (
        SELECT CASE WHEN p.Seq IS NULL THEN 'Added' WHEN c.Seq IS NULL THEN 'Removed' ELSE 'Changed' END AS ChangeType
        FROM cur_rule AS c
        FULL JOIN prev_rule AS p ON p.Mdc = c.Mdc AND p.Seq = c.Seq
        WHERE p.Seq IS NULL OR c.Seq IS NULL
            OR p.Section <> c.Section OR p.Conditions <> c.Conditions OR p.ResultType <> c.ResultType
            OR ISNULL(p.Result, '') <> ISNULL(c.Result, '')
    )
    SELECT 'DiagnosisPdc' AS RuleTable, ChangeType, COUNT(*) AS Changes
    FROM pdc_changes
    WHERE @ID_Previous IS NOT NULL
    GROUP BY ChangeType
    UNION ALL
    SELECT 'Drg', ChangeType, COUNT(*)
    FROM drg_changes
    WHERE @ID_Previous IS NOT NULL
    GROUP BY ChangeType
    UNION ALL
    SELECT 'FlowRule', ChangeType, COUNT(*)
    FROM rule_changes
    WHERE @ID_Previous IS NOT NULL
    GROUP BY ChangeType
END
GO
