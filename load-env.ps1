# Load environment secrets from JSON file and set as local variables
# Supports fuzzy search for environment files

param(
    [string]$SearchTerm = "env"
)

# Fuzzy search for matching files in current directory
$matchingFiles = Get-ChildItem -Path "." -Filter "*$SearchTerm*.json" -File

if ($matchingFiles.Count -eq 0) {
    Write-Error "No JSON files containing '$SearchTerm' found in current directory"
    exit 1
}

if ($matchingFiles.Count -gt 1) {
    Write-Host "Multiple files found containing '$SearchTerm':" -ForegroundColor Yellow
    for ($i = 0; $i -lt $matchingFiles.Count; $i++) {
        Write-Host "[$($i + 1)] $($matchingFiles[$i].Name)"
    }
    Write-Error "Please be more specific with your search term"
    exit 1
}

$EnvFilePath = $matchingFiles[0].FullName
Write-Host "Found environment file: $($matchingFiles[0].Name)" -ForegroundColor Cyan

# Validate file exists (redundant but safe)
if (-not (Test-Path $EnvFilePath)) {
    Write-Error "Environment file not found at: $EnvFilePath"
    exit 1
}

try {
    # Read and parse the JSON file
    $envContent = Get-Content $EnvFilePath -Raw | ConvertFrom-Json
    
    # Extract secrets object
    $secrets = $envContent.secrets
    
    if ($null -eq $secrets) {
        Write-Error "No 'secrets' object found in environment file"
        exit 1
    }
    
    # Set each secret as an environment variable in the current session
    $secrets.PSObject.Properties | ForEach-Object {
        $varName = $_.Name
        $varValue = $_.Value
        
        if ([string]::IsNullOrWhiteSpace($varName)) {
            Write-Warning "Skipping secret with empty name."
            return
        }

        # Export value to this PowerShell session's environment block
        Set-Item -Path "Env:$varName" -Value $varValue -Force
        Write-Host "✓ Set environment variable: $varName" -ForegroundColor Green
    }
    
    Write-Host "`nAll environment variables loaded successfully!" -ForegroundColor Cyan
    
}
catch {
    Write-Error "Failed to load environment file: $_"
    exit 1
}
