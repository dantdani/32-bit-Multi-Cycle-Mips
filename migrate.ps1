param(
    [string]$Source = "C:\cygwin64\home\Dandi Tilahun\cs1410_lab\lab4_updated",
    [string]$Dest = $PSScriptRoot
)

Write-Host "Migrating project from '$Source' to '$Dest'..." -ForegroundColor Cyan

if (-not (Test-Path $Source)) {
    Write-Error "Source path '$Source' does not exist! Please check the path."
    exit 1
}

# 1. Copy everything first (excluding common junk)
$Exclude = @('.git', '.vs', '.vscode', '.idea', 'work', 'trans', '*.bit', '*.jou', '*.log', '*.dcp', '*.wdb')
Write-Host "Copying files..."
Copy-Item "$Source\*" -Destination $Dest -Recurse -Force -ErrorAction SilentlyContinue

# 2. Organize into folders
Write-Host "Organizing files..."

# Ensure folders exist
$Folders = @("rtl", "tb", "assembler", "fpga", "client", "tests", "docs")
foreach ($f in $Folders) {
    if (-not (Test-Path "$Dest\$f")) { New-Item "$Dest\$f" -ItemType Directory | Out-Null }
}

# Helper to move files by extension/pattern
function Move-Files ($pattern, $targetDir) {
    Get-ChildItem -Path $Dest -Filter $pattern -File | ForEach-Object {
        $files = $_
        # Don't move if already in target
        if ($files.DirectoryName -ne "$Dest\$targetDir") {
             Move-Item $files.FullName "$Dest\$targetDir" -Force
        }
    }
}

# Move Logic (Adjust based on likely structure)
Move-Files "*.v" "rtl"
Move-Files "*.sv" "rtl"
Move-Files "*.vh" "rtl"
Move-Files "*.xdc" "fpga"
Move-Files "*.s" "tests"
Move-Files "*.asm" "tests"
Move-Files "*.py" "assembler"

# Move Testbenches from rtl to tb if mixed
Get-ChildItem "$Dest\rtl" -Filter "*tb.v" | Move-Item -Destination "$Dest\tb" -Force
Get-ChildItem "$Dest\rtl" -Filter "*testbench.v" | Move-Item -Destination "$Dest\tb" -Force
Get-ChildItem "$Dest\rtl" -Filter "*test.v" | Move-Item -Destination "$Dest\tb" -Force

# 3. Clean up junk files
Write-Host "Cleaning artifacts..."
$JunkExtensions = @("*.log", "*.jou", "*.bit", "*.dcp", "*.pb", "*.wdb", "*.str", "*.os", "*.bin", "*.mcs", "*.vcd")
foreach ($ext in $JunkExtensions) {
    Get-ChildItem -Path $Dest -Include $ext -Recurse | Remove-Item -Force
}

# Remove specific folders commonly generated
$JunkFolders = @(".Xil", ".runs", ".sim", ".srcs", ".gen", "xsim.dir", "program")
foreach ($jf in $JunkFolders) {
    if (Test-Path "$Dest\$jf") { Remove-Item "$Dest\$jf" -Recurse -Force }
}

# 4. Rename files removing "cs1410", "lab4"
Write-Host "Renaming files..." -ForegroundColor Yellow
Get-ChildItem -Path $Dest -Recurse | Where-Object { $_.Name -match "cs1410|lab4|course" } | ForEach-Object {
    $newName = $_.Name -replace "cs1410","" -replace "lab4","" -replace "course","" -replace "__","_" -replace "^_",""
    $newPath = Join-Path $_.DirectoryName $newName
    if ($newName -ne $_.Name) {
        Write-Host "Renaming '$($_.Name)' -> '$newName'"
        Rename-Item $_.FullName $newName
    }
}

# 5. Git Init
Write-Host "Initializing Git..."
Set-Location $Dest
if (-not (Test-Path ".git")) {
    git init
}
git add .
git commit -m "Import MIPS32 multicycle CPU sources and structure"


Write-Host "Migration complete!" -ForegroundColor Green
Write-Host "Next steps:"
Write-Host "1. Review the files in '$Dest' to ensure correct placement."
Write-Host "2. Run: git push -u origin main"
