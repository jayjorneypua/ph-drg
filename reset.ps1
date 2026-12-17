# Full reset: drops PhDrg, deploys it again, loads the files in data\ as version 1.
# Needs PHDRG_LOADER_PWD and PHDRG_API_PWD set (setx once each, then open a new terminal).
# Ends by running the official grouper test cases.
param([string]$Server = "localhost")
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
& .venv\Scripts\python tools\deploy_db.py --server $Server --drop
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& .venv\Scripts\python tools\pipeline.py --server $Server --local
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& .venv\Scripts\python tools\test_grouper.py --server $Server
exit $LASTEXITCODE
