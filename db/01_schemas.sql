--=====================================================================================================
--                                        Schemas
--=====================================================================================================
-- Purpose:  pipeline = run control and rule versions, annex = raw PhilHealth files as loaded,
--           drg = typed rule tables per version, test = official test cases and check results.
--           All owned by dbo so procedure ownership chaining covers the tables.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the schemas.
--=====================================================================================================
IF SCHEMA_ID('pipeline') IS NULL EXEC('CREATE SCHEMA pipeline AUTHORIZATION dbo')
IF SCHEMA_ID('annex') IS NULL EXEC('CREATE SCHEMA annex AUTHORIZATION dbo')
IF SCHEMA_ID('drg') IS NULL EXEC('CREATE SCHEMA drg AUTHORIZATION dbo')
IF SCHEMA_ID('test') IS NULL EXEC('CREATE SCHEMA test AUTHORIZATION dbo')
GO
