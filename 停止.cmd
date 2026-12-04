@echo off
chcp 936 >nul
title 停止记账助手
echo ============================================
echo    正在停止记账助手（关闭占用 8501 端口的进程）
echo ============================================
echo.
set FOUND=0
for /f "tokens=5" %%a in ('netstat -ano ^| findstr ":8501" ^| findstr "LISTENING"') do (
    echo    结束进程 PID=%%a
    taskkill /F /PID %%a >nul 2>&1
    set FOUND=1
)
if "%FOUND%"=="0" (
    echo    没有发现正在运行的程序（8501 端口空闲）
) else (
    echo.
    echo    已停止。可以重新双击 启动.cmd 再开。
)
echo.
echo 按任意键关闭本窗口。
pause >nul
