param (
    [string]$searchStr,
    [string]$secondArg
)

# If no argument, go one directory up
if (-not $searchStr) {
    Set-Location ..
    return
}

# Print help
if ($searchStr -eq "?") {
    Write-Output "__BATMOBILE__"
    Write-Output '--     "c mydir"     cd into the first directory with string contains match'
    Write-Output '--     "c my dir"    cd into the first directory with string contains match for both arguments'
    Write-Output '--     "c"           cd..'
    Write-Output '--     "c mydir -l"  List all matches and remember your choice for future use'
    return
}

# If the argument contains a slash, treat it as a path
if ($searchStr -match "/") {
    Set-Location $searchStr
    return
}
# Retrieve all directories once
$allDirs = Get-ChildItem -Directory

# Handle exact match first (highest priority)
$exactMatch = $allDirs | Where-Object { $_.Name -eq $searchStr }
if ($exactMatch) {
    Set-Location $exactMatch.FullName
    return
}

# Handle partial match
if (-not $secondArg) {
    $partialMatch = $allDirs | Where-Object { $_.Name -like "*$searchStr*" }
    if ($partialMatch) {
        Set-Location $partialMatch[0].FullName # Navigate to the first match
        return
    }
}

# Handle list choice (-l)
if ($secondArg -eq "-l") {
    $matches = $allDirs | Where-Object { $_.Name -like "*$searchStr*" }
    if (-not $matches) {
        Write-Output "No directory contains string '$searchStr'"
        return
    }

    # Display matches to the user
    for ($i = 0; $i -lt $matches.Count; $i++) {
        Write-Output "$($i + 1). $($matches[$i].FullName)"
    }

    # Prompt user for selection
    $choice = Read-Host "Enter the number of the directory to cd into"
    
    if ([int]::TryParse($choice, [ref]$null) -and $choice -ge 1 -and $choice -le $matches.Count) {
        Set-Location $matches[$choice - 1].FullName
        return
    } else {
        Write-Output "Invalid index choice"
        return
    }
}

# Handle multi-string search (e.g., "my dir")
if ($secondArg) {
    $multiMatch = $allDirs | Where-Object { 
        $_.Name -like "*$searchStr*" -and $_.Name -like "*$secondArg*" 
    }
    if ($multiMatch) {
        Set-Location $multiMatch[0].FullName # Navigate to the first match
        return
    }
}

# If no directory was found
Write-Output "No directory contains string '$searchStr'"