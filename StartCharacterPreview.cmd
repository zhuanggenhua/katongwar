@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
where py >nul 2>nul
if not errorlevel 1 (
    py -3 -X utf8 "tools\character_preview\server.py" --ensure
) else (
    python -X utf8 "tools\character_preview\server.py" --ensure
)
if errorlevel 1 (
    echo.
    echo 角色预览服务启动失败，请检查上方错误信息。
    pause
    exit /b 1
)
echo.
echo 可将上方地址放入 Codex 内置浏览器；本窗口可关闭。
endlocal
