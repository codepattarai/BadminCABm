@echo off
rem  Usage:  git_commit.bat ..\commit_msg.txt
rem  Commits all changes using the text file as the message, then pushes.
rem  Keep this file in the project folder.
setlocal
if "%~1"=="" (echo Usage: git_commit.bat message_file.txt & exit /b 1)
set "MSG=%~f1"
if not exist "%MSG%" (echo File not found: %MSG% & exit /b 1)
cd /d "%~dp0"

rem Only ever push the mobile app to the BadminCABm repository.
git remote get-url origin | findstr /i /c:"codepattarai/badmincabm" >nul || (
  echo STOPPED: origin is not the BadminCABm repository.
  goto fail
)


git add -A || goto fail

rem Safety: never add signing keys or promo codes. Removing them is allowed.
git diff --cached --name-only --diff-filter=ACMR | findstr /i /r "key\.properties \.jks \.keystore promotion_codes" && (
  echo STOPPED: the files above are secret. Add them to .gitignore.
  git reset >nul
  goto fail
)

git diff --cached --quiet && (echo Nothing to commit. & exit /b 0)

echo.
echo Branch:
git branch --show-current
echo Files to commit:
git --no-pager diff --cached --name-status
echo.
echo Message:
type "%MSG%"
echo.
choice /m "Commit and push"
if errorlevel 2 (git reset >nul & echo Cancelled. & exit /b 0)

git commit -F "%MSG%" || goto fail
git push -u origin HEAD || goto fail
echo DONE.
exit /b 0

:fail
echo Did not complete. Check the message above.
exit /b 1
