@echo off
REM Usage: git p "Your commit message"
IF "%~1"=="" (
    echo Please provide a commit message.
    exit /b 1
)
git add .
git commit -m "%~1"
git push