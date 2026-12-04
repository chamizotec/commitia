@echo off
rem Atalho do CommitIA para PowerShell e CMD.
rem Localiza o Git Bash e repassa os argumentos para o script bash do commitia.
rem Nao usa bash do PATH: no Windows, bash.exe em System32 e o WSL.
rem O script bash pode estar: ao lado deste arquivo (instalacao), em bin\ (ZIP portatil)
rem ou em ..\bin\ (clone do repositorio, com a pasta installer\ no PATH).
setlocal

set "CI_SCRIPT="
if exist "%~dp0commitia" set "CI_SCRIPT=%~dp0commitia"
if not defined CI_SCRIPT if exist "%~dp0bin\commitia" set "CI_SCRIPT=%~dp0bin\commitia"
if not defined CI_SCRIPT if exist "%~dp0..\bin\commitia" for %%I in ("%~dp0..\bin\commitia") do set "CI_SCRIPT=%%~fI"

if not defined CI_SCRIPT (
  echo Script bash do commitia nao encontrado ao lado de "%~f0" 1>&2
  exit /b 1
)

set "CI_BASH="
if defined COMMITIA_GIT_BASH if exist "%COMMITIA_GIT_BASH%" set "CI_BASH=%COMMITIA_GIT_BASH%"
if not defined CI_BASH if exist "%ProgramFiles%\Git\bin\bash.exe" set "CI_BASH=%ProgramFiles%\Git\bin\bash.exe"
if not defined CI_BASH if exist "%LOCALAPPDATA%\Programs\Git\bin\bash.exe" set "CI_BASH=%LOCALAPPDATA%\Programs\Git\bin\bash.exe"
rem Git instalado pelo Scoop
if not defined CI_BASH if defined SCOOP if exist "%SCOOP%\apps\git\current\bin\bash.exe" set "CI_BASH=%SCOOP%\apps\git\current\bin\bash.exe"
if not defined CI_BASH if exist "%USERPROFILE%\scoop\apps\git\current\bin\bash.exe" set "CI_BASH=%USERPROFILE%\scoop\apps\git\current\bin\bash.exe"
rem Git do PATH em layout padrao: <git>\cmd\git.exe e <git>\bin\bash.exe
if not defined CI_BASH for %%G in (git.exe) do if exist "%%~dp$PATH:G..\bin\bash.exe" for %%B in ("%%~dp$PATH:G..\bin\bash.exe") do set "CI_BASH=%%~fB"

if not defined CI_BASH (
  echo Git Bash nao encontrado. Instale o Git para Windows: https://git-scm.com/download/win 1>&2
  exit /b 1
)

set "MSYS_NO_PATHCONV=1"
"%CI_BASH%" "%CI_SCRIPT%" %*
exit /b %ERRORLEVEL%
