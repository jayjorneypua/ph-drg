--=====================================================================================================
--                                        Security pipeline_loader role
--=====================================================================================================
-- Purpose:  The only permissions the pipeline login gets: write the raw annex tables and execute the
--           pipeline, build and check procedures. No DDL, no direct writes to drg or pipeline tables
--           (ownership chaining lets the dbo-owned procedures do that). The login itself is created
--           by tools\deploy_db.py from the PHDRG_LOADER_PWD environment variable.
--           The API role (execute on the grouper procedures only) comes with the API.
-- History:
-- 2026-12-17  Jay Jorney Pua          Created the role and its grants.
--=====================================================================================================
IF DATABASE_PRINCIPAL_ID('pipeline_loader') IS NULL
    CREATE ROLE pipeline_loader AUTHORIZATION dbo
GO
GRANT SELECT, INSERT, DELETE ON SCHEMA::annex TO pipeline_loader
GO
GRANT EXECUTE ON SCHEMA::pipeline TO pipeline_loader
GO
GRANT EXECUTE ON SCHEMA::drg TO pipeline_loader
GO
GRANT EXECUTE ON SCHEMA::test TO pipeline_loader
GO
GRANT SELECT ON SCHEMA::pipeline TO pipeline_loader
GO

-- the API login: runs the grouper and nothing else (the proc reads the tables through ownership chaining)
IF DATABASE_PRINCIPAL_ID('grouper_api') IS NULL
    CREATE ROLE grouper_api AUTHORIZATION dbo
GO
GRANT EXECUTE ON OBJECT::drg.spClaim_Group TO grouper_api
GO
