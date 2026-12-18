--=====================================================================================================
--                                        test GrouperCase data
--=====================================================================================================
-- Purpose:  Loads the grouper test cases: the manual's worked examples (M*, BOX*) and one targeted
--           case per flowchart condition type (CT*). Diagnosis codes without dots, same as Annex C
--           (J18.9 -> J189); procedure codes are RVS, or ICD-9-CM with a dot.
--           CT cases were designed on the PhilHealth files (Annex B, Annex C, flow_rules.csv) so each
--           lands on the rule in ExpectedRuleMdc / ExpectedRuleSeq; expected DC and DRG follow from
--           that rule and Annex C D1 at PCCL 0 (no CC that counts).
--           Rerunnable: deletes and reinserts.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the script.
-- 2026-12-18  Jay Jorney Pua          Added the CT cases (one per condition type).
-- 2026-12-18  Jay Jorney Pua          Added CT26-CT27: regression cases for the B3 ICD-9 leading-zero fix.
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

INSERT INTO test.GrouperCaseProc (ID_GrouperCase, Seq, Code, Laterality)
VALUES
      ('M362', 1, '66987', 'R')
    , ('M362', 2, '66987', 'L')
    , ('BOX4B', 1, '43312', NULL)

INSERT INTO test.GrouperCase (ID, Source, Covers, AgeYears, AgeDays, AdmWtG, Sex, LosDays, LosHours, DischargeType, Pdx
    , ExpectedPdxAfterSubstitution, ExpectedMdc, ExpectedPdc, ExpectedDc, ExpectedPccl, ExpectedDrg
    , ExpectedRuleMdc, ExpectedRuleSeq, ExpectedMessage, ExpectedNeedsReview, AssumptionNote)
VALUES
      ('CT01', 'Condition LosHours', 'LosHours', 40, NULL, NULL, 'M', NULL, 12, NULL, 'J189', NULL, '28', NULL, NULL, NULL, NULL, '00', 20, 903, 0, '12 h stay: outpatient, MDC 28, not paid')
    , ('CT02', 'Condition LosDays', 'LosDays, ProcAx', 40, NULL, NULL, 'M', 21, NULL, NULL, 'A066', NULL, '01', NULL, '0116', 0, '01160', '01', 20, NULL, 0, 'temporary tracheostomy, LOS 21 days (boundary >=21)')
    , ('CT03', 'Condition Age', 'Age', 55, NULL, NULL, 'M', 5, NULL, NULL, 'A185', NULL, '02', NULL, '0251', 0, '02510', '02', 190, NULL, 0, 'age 55 (boundary >54)')
    , ('CT04', 'Condition AgeDays', 'AgeDays', NULL, 27, 3000, 'M', 5, NULL, NULL, 'P599', NULL, '15', NULL, '1554', NULL, '15540', '00', 90, NULL, 0, 'newborn 27 days old (boundary <28)')
    , ('CT05', 'Condition AdmWtG', 'AdmWtG', NULL, 3, 2500, 'M', 5, NULL, NULL, 'P599', NULL, '15', NULL, '1554', NULL, '15540', '15', 100, NULL, 0, 'newborn 2,500 g (boundary >2499)')
    , ('CT06', 'Condition AdmWtG', 'AdmWtG', NULL, 3, 2499, 'M', 5, NULL, NULL, 'P599', NULL, '15', NULL, '1553', NULL, '15530', '15', 160, NULL, 0, 'newborn 2,499 g: falls to the >1499 rule')
    , ('CT07', 'Condition NoAdmWt', 'NoAdmWt', NULL, 28, NULL, 'M', 5, NULL, NULL, 'P599', NULL, '15', NULL, '1554', NULL, '15540', '15', 130, NULL, 0, '28 days old, no weight: PDx MDC 15 route, NoAdmWt rule')
    , ('CT08', 'Condition PdxMdc', 'PdxMdc, MdcProcOrLevel', 40, NULL, NULL, 'M', 5, NULL, NULL, 'B200', NULL, '25', NULL, '2552', 0, '25520', '00', 80, 901, 1, 'HIV PDx: MDC 25; OR level rules above are open -> NeedsReview')
    , ('CT09', 'Condition PdxTrauma', 'PdxTrauma, DxTraumaSites, ProcSite', 40, NULL, NULL, 'M', 5, NULL, NULL, 'S061', NULL, '24', NULL, '2450', 0, '24500', '00', 60, 901, 1, 'head + neck injury: multiple trauma MDC 24; trauma procedure site rules open -> NeedsReview')
    , ('CT10', 'Condition ProcTraumaSites', 'ProcTraumaSites', 40, NULL, NULL, 'M', 5, NULL, NULL, 'S061', NULL, '01', NULL, '0165', 0, '01650', '00', 110, 901, 1, 'single head injury: trauma procedure sites rule (00/70) open -> NeedsReview')
    , ('CT11', 'Condition PdxPdc', 'PdxPdc', 40, NULL, NULL, 'M', 5, NULL, NULL, 'G041', NULL, '01', NULL, '0150', 0, '01500', '01', 190, NULL, 0, 'PDx PDC 1A')
    , ('CT12', 'Condition DxPdc', 'DxPdc', 40, NULL, NULL, 'M', 5, NULL, NULL, 'T312', NULL, '22', NULL, '2250', 0, '22500', '22', 40, NULL, 0, 'burn PDx: DxPdc 22A')
    , ('CT13', 'Condition PdxAx', 'PdxAx, ProcPdc', 40, NULL, NULL, 'M', 5, NULL, NULL, 'B181', NULL, '00', NULL, '0001', 0, '00019', '00', 30, NULL, 0, 'hepatitis B + liver transplant: pre-MDC transplant DC 0001')
    , ('CT14', 'Condition SdxAx', 'SdxAx', 40, NULL, NULL, 'M', 5, NULL, NULL, 'I210', NULL, '05', NULL, '0552', 0, '05520', '05', 130, NULL, 0, 'AMI + SDx with AX 5CX; SDx used for DC, not for PCCL')
    , ('CT15', 'Condition DxAx', 'DxAx', 40, NULL, NULL, 'F', 5, NULL, NULL, 'O102', NULL, '14', NULL, '1452', NULL, '14521', '14', 350, NULL, 0, 'hypertension in pregnancy: antenatal section, DxAx 14FX')
    , ('CT16', 'Condition ProcPdc', 'ProcPdc', 40, NULL, NULL, 'M', 5, NULL, NULL, 'A066', NULL, '01', NULL, '0117', 0, '01170', '01', 50, NULL, 0, 'ProcPdc 1PL')
    , ('CT17', 'Condition ProcAx', 'ProcAx, Goto', 28, NULL, NULL, 'F', 5, NULL, NULL, 'O820', NULL, '14', NULL, '1401', NULL, '14010', '14', 240, NULL, 0, 'cesarean delivery, RVS 59514 -> AX 14PBX, delivery split')
    , ('CT18', 'Condition DischType', 'DischType', 40, NULL, NULL, 'M', 5, NULL, 'Transferred', 'I600', NULL, '01', NULL, '0175', 0, '01750', '01', 290, NULL, 0, 'subarachnoid haemorrhage, transferred out')
    , ('CT19', 'Condition SdxAxCount', 'SdxAxCount', NULL, 3, 3000, 'M', 5, NULL, NULL, 'P000', NULL, '15', NULL, '1554', NULL, '15543', '15', 260, NULL, 0, 'newborn with 2 SDx AX 15BX: split suffix 3')
    , ('CT20', 'Condition DxAxCount', 'DxAxCount', 28, NULL, NULL, 'F', 5, NULL, NULL, 'O800', NULL, '14', NULL, '1450', NULL, '14503', '14', 370, NULL, 0, 'delivery with 2 dx AX 14CX: split suffix 3')
    , ('CT21', 'Condition DxAx', 'DxAx', 28, NULL, NULL, 'F', 5, NULL, NULL, 'O800', NULL, '14', NULL, '1450', NULL, '14502', '14', 390, NULL, 0, 'delivery with 1 dx AX 14CX: split suffix 2 (count boundary)')
    , ('CT22', 'Condition ProcAxCount', 'ProcAxCount', 40, NULL, NULL, 'M', 5, NULL, NULL, 'A180', NULL, '08', NULL, '0801', 0, '08010', '08', 90, NULL, 0, '2 hip revision procs AX 8PCX: count >1')
    , ('CT23', 'Condition AnyOrProc', 'AnyOrProc', 40, NULL, NULL, 'M', 5, NULL, NULL, 'C910', NULL, '17', NULL, '1701', 0, '17010', '17', 30, NULL, 0, 'leukaemia + OR procedure')
    , ('CT24', 'Condition UnacceptableObCombination', 'UnacceptableObCombination', 28, NULL, NULL, 'F', 5, NULL, NULL, 'O000', NULL, '14', NULL, '2652', NULL, '26529', '14', 10, NULL, 0, 'abortive outcome PDx + delivery SDx: unacceptable combination')
    , ('CT25', 'Condition Else', 'Else', 40, NULL, NULL, 'M', 5, NULL, NULL, 'A000', NULL, '06', NULL, '0657', 0, '06570', '00', 110, NULL, 0, 'cholera: pre-MDC Else -> PDx MDC 06')
    , ('CT26', 'B3 ICD-9 fix', 'ProcAx', 28, NULL, NULL, 'F', 5, NULL, NULL, 'O820', NULL, '14', NULL, '1401', NULL, '14010', '14', 240, NULL, 0, 'c-section coded as ICD-9 74.1: AX 14PBX (was put on 07.41 adrenal before the fix)')
    , ('CT27', 'B3 ICD-9 fix', 'ProcAx', 40, NULL, NULL, 'M', 5, NULL, NULL, 'I210', NULL, '05', NULL, '0528', 0, '05289', '05', 70, NULL, 0, 'AMI + PTCA on 2 vessels (00.66 + 00.41): AX 5PFX (00.41 had no AX before the fix)')

INSERT INTO test.GrouperCaseSdx (ID_GrouperCase, Seq, Sdx)
VALUES
      ('CT09', 1, 'S131')
    , ('CT14', 1, 'G463')
    , ('CT19', 1, 'Q442')
    , ('CT19', 2, 'I38')
    , ('CT20', 1, 'O140')
    , ('CT20', 2, 'O2440')
    , ('CT21', 1, 'O140')
    , ('CT24', 1, 'O600')

INSERT INTO test.GrouperCaseProc (ID_GrouperCase, Seq, Code, Laterality)
VALUES
      ('CT02', 1, '31.1', NULL)
    , ('CT13', 1, '50.51', NULL)
    , ('CT16', 1, '99.71', NULL)
    , ('CT17', 1, '59514', NULL)
    , ('CT22', 1, '00.70', NULL)
    , ('CT22', 2, '00.71', NULL)
    , ('CT23', 1, '01.10', NULL)
    , ('CT26', 1, '74.1', NULL)
    , ('CT27', 1, '00.66', NULL)
    , ('CT27', 2, '00.41', NULL)
GO
