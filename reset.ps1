# Full reset: drops PhDrg, deploys it again, loads the files in data\ as version 1.
# Needs PHDRG_LOADER_PWD set (setx PHDRG_LOADER_PWD "..." once, then open a new terminal).
param([string]$Server = "localhost")
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
& .venv\Scripts\python tools\deploy_db.py --server $Server --drop
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& .venv\Scripts\python tools\pipeline.py --server $Server --local
exit $LASTEXITCODE
