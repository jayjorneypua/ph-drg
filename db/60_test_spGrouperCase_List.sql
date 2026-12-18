--=====================================================================================================
--                                       test spGrouperCase_List
--=====================================================================================================
-- Purpose:  The grouper test cases (test.GrouperCase) as claim JSON for drg.spClaim_Group, with the
--           expected results. Cases give age and LOS, not dates, so dates are built from a fixed
--           admission (2026-10-01 08:00): birth date from AgeYears, or AgeDays for newborns.
--           Discharge type not given = IMPROVED.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the procedure.
-- 2026-12-18  Jay Jorney Pua          Added AgeDays, admission weight and the expected rule, message and
--                                     NeedsReview columns.
--=====================================================================================================
CREATE OR ALTER PROCEDURE test.spGrouperCase_List
AS BEGIN
    SET NOCOUNT ON

    DECLARE @AdmissionTime DATETIME2(0) = '2026-10-01T08:00:00'

    ;WITH case_claim AS
    (
        SELECT grouper_case.ID
          , grouper_case.Sex
          , CASE
                WHEN grouper_case.AgeDays IS NOT NULL THEN DATEADD(DAY, -grouper_case.AgeDays, CAST(@AdmissionTime AS DATE))
                ELSE DATEADD(YEAR, -grouper_case.AgeYears, CAST(@AdmissionTime AS DATE))
            END AS DateOfBirth
          , CAST(grouper_case.AdmWtG / 1000.0 AS DECIMAL(9, 3)) AS AdmissionWeightKg
          , CASE
                WHEN grouper_case.LosHours IS NOT NULL THEN DATEADD(HOUR, grouper_case.LosHours, @AdmissionTime)
                ELSE DATEADD(DAY, grouper_case.LosDays, @AdmissionTime)
            END AS DischargeTime
          , UPPER(ISNULL(grouper_case.DischargeType, 'Improved')) AS Disposition
          , grouper_case.Pdx
        FROM test.GrouperCase AS grouper_case
    )
    SELECT grouper_case.ID
      , grouper_case.ExpectedPdxAfterSubstitution
      , grouper_case.ExpectedMdc
      , grouper_case.ExpectedPdc
      , grouper_case.ExpectedDc
      , grouper_case.ExpectedPccl
      , grouper_case.ExpectedDrg
      , grouper_case.ExpectedRuleMdc
      , grouper_case.ExpectedRuleSeq
      , grouper_case.ExpectedMessage
      , grouper_case.ExpectedNeedsReview
      , (
            SELECT case_claim.ID AS claimKey
              , case_claim.Sex AS sex
              , CONVERT(VARCHAR(10), case_claim.DateOfBirth, 23) AS dateOfBirth
              , CONVERT(VARCHAR(19), @AdmissionTime, 126) AS admissionDateTime
              , CONVERT(VARCHAR(19), case_claim.DischargeTime, 126) AS dischargeDateTime
              , case_claim.Disposition AS disposition
              , case_claim.AdmissionWeightKg AS admissionWeightKg
              , case_claim.Pdx AS pdx
              , JSON_QUERY(ISNULL((SELECT '[' + STRING_AGG('"' + STRING_ESCAPE(case_sdx.Sdx, 'json') + '"', ',') WITHIN GROUP (ORDER BY case_sdx.Seq) + ']'
                                   FROM test.GrouperCaseSdx AS case_sdx
                                   WHERE case_sdx.ID_GrouperCase = case_claim.ID), '[]')) AS sdx
              , JSON_QUERY(ISNULL((SELECT case_proc.Code AS code
                                     , case_proc.Laterality AS laterality
                                   FROM test.GrouperCaseProc AS case_proc
                                   WHERE case_proc.ID_GrouperCase = case_claim.ID
                                   ORDER BY case_proc.Seq
                                   FOR JSON PATH), '[]')) AS procedures
            FROM case_claim
            WHERE case_claim.ID = grouper_case.ID
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ) AS ClaimJson
    FROM test.GrouperCase AS grouper_case
    ORDER BY grouper_case.ID
END
GO
