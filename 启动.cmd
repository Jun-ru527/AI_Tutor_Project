@echo off
chcp 936 >nul
title 记账助手（正在运行）
rem 优先用脚本所在目录（%~dp0），这样谁双击都能在自己的机器上跑
cd /d "%~dp0"
echo ============================================
echo    个人记账助手 正在启动
echo    当前目录：%CD%
echo    浏览器会自动打开 http://localhost:8501
echo.
echo    【怎么停止】三种方式任选：
echo      1. 在本窗口按 Ctrl + C
echo      2. 直接关掉本窗口
echo      3. 双击同目录下的 停止.cmd
echo    注意：只关浏览器标签页不会停止程序，服务仍在后台运行。
echo ============================================
echo.
python -m streamlit run app.py
echo.
echo 程序已停止，按任意键关闭本窗口。
pause >nul
