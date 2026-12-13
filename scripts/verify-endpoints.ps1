# PowerShell Verification Script for 3-Tier AWS ALB & DB Health Endpoints
# Usage: .erify-endpoints.ps1 -AlbDns "<YOUR_ALB_DNS_NAME>" -Port <YOUR_HTTP_PORT>
param(
    [Parameter(Mandatory=$true)]
    [string]$AlbDns,

    [Parameter(Mandatory=$true)]
    [int]$Port,

    [string]$HealthPath = "/api/health"
)

Write-Host "`n1. Resolving ALB DNS..." -ForegroundColor Cyan
nslookup $AlbDns

Write-Host "`n2. Testing TCP Port $Port connectivity..." -ForegroundColor Cyan
Test-NetConnection -ComputerName $AlbDns -Port $Port

Write-Host "`n3. Testing Static Health Page (GET /)..." -ForegroundColor Cyan
$rootResp = Invoke-WebRequest -Uri "http://${AlbDns}:${Port}/" -UseBasicParsing -TimeoutSec 10
Write-Host "HTTP Status:" $rootResp.StatusCode

Write-Host "`n4. Testing Live RDS Connectivity (GET $HealthPath)..." -ForegroundColor Cyan
$apiResp = Invoke-WebRequest -Uri "http://${AlbDns}:${Port}${HealthPath}" -UseBasicParsing -TimeoutSec 10
Write-Host "HTTP Status:" $apiResp.StatusCode
Write-Host "Response Body:" $apiResp.Content
