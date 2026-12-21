@echo off
setlocal
cd /d "%~dp0"

if not exist "venv\Scripts\uvicorn.exe" (
    echo [ERROR] Khong tim thay venv\Scripts\uvicorn.exe
    echo Hay tao venv va cai dat requirements.txt truoc:
    echo   python -m venv venv
    echo   venv\Scripts\pip install -r requirements.txt
    pause
    exit /b 1
)

if not exist ".env" (
    if exist ".env.example" (
        echo [INFO] Tao file .env tu .env.example...
        copy /Y ".env.example" ".env" >nul
    )
)

echo ==================================================
echo   Smart Study Backend (FastAPI + ChromaDB RAG)
echo   Swagger UI : http://localhost:8000/docs
echo   Local/iOS  : http://localhost:8000/api/v1
echo   Emulator   : http://10.0.2.2:8000/api/v1
echo ==================================================
echo.

"venv\Scripts\uvicorn.exe" app.main:app --host 0.0.0.0 --port 8000 --reload

pause
