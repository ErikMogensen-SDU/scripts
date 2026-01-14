# Command to add PAT:
# [System.Environment]::SetEnvironmentVariable("AZDO_PAT", "YOUR_PAT_HERE", "User")

param(
    [Parameter(Mandatory=$false)]
    [string]$Project = 'FairValidation',             # e.g. SDUCoreProjects
    [Parameter(Mandatory=$false)]
    [string]$WorkItemType = 'Task',        # e.g. Task, Bug, Product Backlog Item
    [Parameter(Mandatory=$true)]
    [string]$Title,
    [Parameter(Mandatory=$true)]
    [string]$Description,
    [Parameter(Mandatory=$true)]
    [string]$BugfixOrFeature,
    [Parameter(Mandatory=$false)]
    [string]$BaseBranch = 'main',
    [Parameter(Mandatory=$false)]
    [string]$AssignedTo = 'ca-mogensen@sdunet.dk'
)

$OrgUrl = "https://dev.azure.com/SDUCoreProjects"
$Title = "$BugfixOrFeature/$Title"

if (-not $env:AZDO_PAT) {
    throw "AZDO_PAT environment variable not set. Create PAT and set AZDO_PAT."
}

$base64Auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$($env:AZDO_PAT)"))

$uri = $OrgUrl + "/" + $Project + "/_apis/wit/workitems/" + "`$" + $WorkItemType + "?api-version=7.1-preview.3"

$operations = @()

$operations += @{
    op    = "add"
    path  = "/fields/System.Title"
    value = $Title
}

if ($AssignedTo) {
    $operations += @{
        op    = "add"
        path  = "/fields/System.AssignedTo"
        value = $AssignedTo
    }
}

if ($Description) {
    $operations += @{
        op    = "add"
        path  = "/fields/System.Description"
        value = $Description
    }
}

# Manually construct JSON array to ensure proper formatting
$jsonOps = $operations | ConvertTo-Json -Depth 10 -Compress

# If single operation, wrap in brackets manually
if (-not $jsonOps.StartsWith("[")) {
    $jsonBody = "[$jsonOps]"
} else {
    $jsonBody = $jsonOps
}

Write-Host "Creating work item..." -ForegroundColor Cyan

$response = Invoke-RestMethod -Uri $uri -Method Patch -Headers @{
    "Authorization" = "Basic $base64Auth"
    "Content-Type"  = "application/json-patch+json"
    "Accept"        = "application/json; api-version=7.1-preview.3"
} -Body $jsonBody

$workItemId = $response.id
Write-Host "✓ Created work item #$workItemId" -ForegroundColor Green

# ============================================
# STEP 2: CREATE GIT BRANCH
# ============================================

Write-Host "Creating git branch..." -ForegroundColor Cyan

# Derive a slug from title for branch naming
# Remove the BugfixOrFeature prefix and sanitize
$titleForSlug = $Title -replace "^$BugfixOrFeature/", ""
$slug = ($titleForSlug.ToLower() -replace '[^a-z0-9\- ]', '') -replace '\s+', '-'

$branchName = "$BugfixOrFeature/#$workItemId-$slug"

Write-Host "Branch name: $branchName" -ForegroundColor Yellow

# Fetch latest from base branch
git fetch origin $BaseBranch

# Create and switch to new branch
git checkout -b $branchName "origin/$BaseBranch"

Write-Host "✓ Switched to branch $branchName" -ForegroundColor Green

# Optionally push
$push = Read-Host "Push branch to origin? (y/N)"
if ($push -eq "y" -or $push -eq "Y") {
    git push -u origin $branchName
    Write-Host "✓ Branch pushed to origin" -ForegroundColor Green
} else {
    Write-Host "Branch created locally only" -ForegroundColor Yellow
}

Write-Host "`nSummary:" -ForegroundColor Cyan
Write-Host "  Work Item: #$workItemId" -ForegroundColor Green
Write-Host "  Branch: $branchName" -ForegroundColor Green
