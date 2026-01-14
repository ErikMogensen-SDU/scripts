# Install module (first time only)
# Install-Module Microsoft.Graph.Identity.Governance -Force
# Example usagePattern: 
#.\roles.ps1 -Pattern "FairValidation"
#.\roles.ps1 -Pattern "IntegrationsPlatform"

# Get the group name pattern from script argument
param(
    [Parameter(Mandatory=$false, HelpMessage="Group name pattern to match (e.g., 'fairValidation')")]
    [string]$Pattern = "all"
)

if ([string]::IsNullOrWhiteSpace($Pattern)) {
    $Pattern = "all"
}

$assignAll = ($Pattern.Trim().ToLower() -eq "all")

$DurationHours = 8
$Reason = "Development"
# Connect with group PIM permissions
Connect-MgGraph -Scopes "PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup"

# Get current user context
$context = Get-MgContext
$currentUser = Get-MgUser -UserId $context.Account
$currentUserId = $currentUser.Id

Write-Host "Current User: $($currentUser.UserPrincipalName)"
Write-Host "User ID: $currentUserId`n"

# ========== GET ELIGIBLE GROUPS (DIRECT API) ==========
Write-Host "=== FETCHING ELIGIBLE GROUP ASSIGNMENTS ===" 

$apiUrl = "https://graph.microsoft.com/v1.0/identityGovernance/privilegedAccess/group/eligibilityScheduleInstances?`$filter=principalId eq '$currentUserId'"

try {
    $eligibleGroups = (Invoke-MgGraphRequest -Method GET -Uri $apiUrl).value
    
    if (-not $eligibleGroups -or $eligibleGroups.Count -eq 0) {
        Write-Host "❌ No eligible group assignments found"
        exit 1
    }
    
    Write-Host "✓ Found $($eligibleGroups.Count) eligible group assignment(s)`n"
}
catch {
    Write-Host "❌ Error fetching groups: $($_.Exception.Message)"
    exit 1
}

# ========== FIND MATCHING GROUPS ==========
if ($assignAll) {
    Write-Host "=== 'ALL' MODE: SELECTING EVERY ELIGIBLE GROUP ===" 
}
else {
    Write-Host "=== SEARCHING FOR GROUPS MATCHING '$Pattern' ===" 
}

$matchingGroups = @()
foreach ($group in $eligibleGroups) {
    $groupDetails = Get-MgGroup -GroupId $group.groupId -ErrorAction SilentlyContinue
    $groupName = if ($groupDetails) { $groupDetails.DisplayName } else { "Unknown" }
    
    if ($assignAll -or $groupName -like "*$Pattern*") {
        $matchingGroups += @{
            Group = $group
            GroupName = $groupName
            GroupDetails = $groupDetails
        }
    }
}

if ($matchingGroups.Count -eq 0) {
    if ($assignAll) {
        Write-Host "❌ Could not load any eligible groups"
    }
    else {
        Write-Host "❌ No groups found matching '$Pattern'"
    }
    Write-Host "`nAvailable groups:"
    foreach ($group in $eligibleGroups) {
        $g = Get-MgGroup -GroupId $group.groupId -ErrorAction SilentlyContinue
        Write-Host "  - $($g.DisplayName) ($($group.accessId))"
    }
    exit 1
}

Write-Host "✓ Found $($matchingGroups.Count) matching group(s):`n"

foreach ($match in $matchingGroups) {
    Write-Host "  - $($match.GroupName) ($($match.Group.accessId))"
}

Write-Host "`nDuration: $durationHours hours"
Write-Host "Reason: $reason`n"

# ========== ACTIVATE MATCHING GROUPS ==========
Write-Host "=== ACTIVATING GROUPS ===" 

$activatedCount = 0
$failedCount = 0

foreach ($match in $matchingGroups) {
    $groupName = $match.GroupName
    $group = $match.Group
    
    Write-Host "`nActivating: $groupName ($($group.accessId))..."
    
    # Create activation request
    $scheduleInfo = @{
        startDateTime = Get-Date -AsUTC
        expiration = @{
            type = "AfterDuration"
            duration = "PT${DurationHours}H"
        }
    }
    
    $params = @{
        accessId = $group.accessId
        principalId = $currentUserId
        groupId = $group.groupId
        action = "selfActivate"
        scheduleInfo = $scheduleInfo
        justification = $reason
    }
    
    try {
        $activation = New-MgIdentityGovernancePrivilegedAccessGroupAssignmentScheduleRequest `
            -BodyParameter $params
        
        Write-Host "  ✓ Request ID: $($activation.Id)"
        Write-Host "  ✓ Status: $($activation.Status)"
        $activatedCount++
    }
    catch {
        Write-Host "  ❌ Failed: $($_.Exception.Message)"
        $failedCount++
    }
}

# ========== SUMMARY ==========
Write-Host "`n=== ACTIVATION SUMMARY ===" 
Write-Host "Activated: $activatedCount group(s)"
if ($failedCount -gt 0) {
    Write-Host "Failed: $failedCount group(s)"
}

# ========== VERIFY ACTIVATIONS ==========
Write-Host "`n=== VERIFYING ACTIVATIONS ===" 

Start-Sleep -Seconds 2

$activeApiUrl = "https://graph.microsoft.com/v1.0/identityGovernance/privilegedAccess/group/assignmentScheduleInstances?`$filter=principalId eq '$currentUserId'"

try {
    $activeGroups = (Invoke-MgGraphRequest -Method GET -Uri $activeApiUrl).value
    
    if ($activeGroups -and $activeGroups.Count -gt 0) {
        Write-Host "✓ Active group assignments:"
        foreach ($group in $activeGroups) {
            $g = Get-MgGroup -GroupId $group.groupId -ErrorAction SilentlyContinue
            $groupName = if ($g) { $g.DisplayName } else { $group.groupId }
            
            # Check if this was one of our activated groups
            $wasActivated = $matchingGroups | Where-Object { $_.Group.groupId -eq $group.groupId }
            if ($wasActivated) {
                Write-Host "  ✓ $groupName ($($group.accessId))"
                Write-Host "    Expires: $($group.scheduleInfo.expiration.endDateTime)"
            }
        }
    }
    else {
        Write-Host "⚠ No active assignments yet (may be pending approval)"
    }
}
catch {
    Write-Host "⚠ Could not verify: $($_.Exception.Message)"
}

exit 0
