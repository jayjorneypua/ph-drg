--=====================================================================================================
--                                        test GrouperCase data
--=====================================================================================================
-- Purpose:  Loads the manual's worked examples. Codes without dots, same as Annex C (J18.9 -> J189).
--           Rerunnable: deletes and reinserts.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the script.
--=====================================================================================================
DELETE FROM test.GrouperCaseProc
DELETE FROM test.GrouperCaseSdx
DELETE FROM test.GrouperCase

INSERT INTO test.GrouperCase (ID, Source, AgeYears, Sex, LosDays, LosHours, DischargeType, Pdx
    , ExpectedPdxAfterSubstitution, ExpectedMdc, ExpectedPdc, ExpectedDc, ExpectedPccl, ExpectedDrg, AssumptionNote)
VALUES
      ('M361', 'Manual 3.6.1 Ungroupable case', 35, 'M', 0, 1, NULL, 'S0271', NULL, '26', NULL, '2654', NULL, '26549', 'Discharge type not given')
    , ('M362', 'Manual 3.6.2 Case with no CC', 69, 'F', 2, NULL, NULL, 'H252', NULL, '02', '2PK', '0211', 0, '02110', 'Discharge type not given')
    , ('M363', 'Manual 3.6.3 Case with CC', 68, 'F', 10, NULL, NULL, 'J189', NULL, '04', '4C', '0452', 3, '04523', 'Discharge type not given')
    , ('BOX4A', 'Manual Box 4 cholera, no proc', 30, 'M', 3, NULL, 'Improved', 'A000', NULL, '06', '6G', NULL, NULL, NULL, 'Age, sex, LOS, discharge ASSUMED. Checks MDC + PDC only')
    , ('BOX4B', 'Manual Box 4 cholera + RVS 43312', 30, 'M', 3, NULL, 'Improved', 'A000', NULL, '06', '6PE', NULL, NULL, NULL, 'Age, sex, LOS, discharge ASSUMED. Checks MDC + PDC only')
    , ('BOX2', 'Manual Box 2 dagger-asterisk', 40, 'M', 3, NULL, 'Improved', 'A309', 'G630', NULL, NULL, NULL, NULL, NULL, 'Age, sex, LOS, discharge ASSUMED. Checks substitution only')

INSERT INTO test.GrouperCaseSdx (ID_GrouperCase, Seq, Sdx)
VALUES
      ('M361', 1, 'S0611')
    , ('M361', 2, 'S2240')
    , ('M362', 1, 'E119')
    , ('M363', 1, 'I10')
    , ('M363', 2, 'E119')
    , ('M363', 3, 'I500')
    , ('BOX2', 1, 'G630')

INSERT INTO test.GrouperCaseProc (ID_GrouperCase, Seq, RvsCode, Laterality)
VALUES
      ('M362', 1, '66987', 'R')
    , ('M362', 2, '66987', 'L')
    , ('BOX4B', 1, '43312', NULL)
GO
