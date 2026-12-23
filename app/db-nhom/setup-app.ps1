<#
  Cài procedure của ứng dụng lên 2 CSDL của nhóm (đã chạy 0_CreateDatabase, 1_CreateTables,
  2_AddConstraints và nạp dữ liệu mẫu của nhóm).
    ./setup-app.ps1 -Server localhost                         # Windows Authentication
    ./setup-app.ps1 -Server localhost -User sa -Password "..."  # SQL Authentication
  Thêm -BoQuaDuLieuDemo để không chạy 04_du_lieu_demo.sql.
#>
param(
    [string]$Server = "localhost",
    [string]$User,
    [string]$Password,
    [string]$Original = "FitLifeHub_Original",
    [string]$Optimized = "FitLifeHub",
    [switch]$BoQuaDuLieuDemo
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$auth = if ($User) { @("-U", $User, "-P", $Password) } else { @("-E") }

function Run([string]$db, [string]$file) {
    Write-Host ">> $file ($db)"
    & sqlcmd -S $Server @auth -C -b -I -f 65001 -d $db -i $file
    if ($LASTEXITCODE -ne 0) { throw "Lỗi khi chạy $file trên $db" }
}

Run $Original  "01_app_chung.sql"
Run $Optimized "01_app_chung.sql"
Run $Original  "02_app_original.sql"
Run $Optimized "03_app_optimized.sql"
if (-not $BoQuaDuLieuDemo) {
    Run $Original  "04_du_lieu_demo.sql"
    Run $Optimized "04_du_lieu_demo.sql"
}
Write-Host "Xong."
