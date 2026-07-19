$ErrorActionPreference = 'Stop'

[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$sourceDirectory = $PSScriptRoot
$destination = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Cursors\XiaoKe'
$cursorKey = 'HKCU:\Control Panel\Cursors'
$schemeKey = 'HKCU:\Control Panel\Cursors\Schemes'

$cursorMap = @(
    [pscustomobject]@{ Source = '正常选择.cur';          Target = 'Arrow.cur';       Registry = 'Arrow';       SystemId = 32512 }
    [pscustomobject]@{ Source = '帮助选择.cur';          Target = 'Help.cur';        Registry = 'Help';        SystemId = 32651 }
    [pscustomobject]@{ Source = '后台运行.cur';          Target = 'AppStarting.cur'; Registry = 'AppStarting'; SystemId = 32650 }
    [pscustomobject]@{ Source = '忙.cur';                Target = 'Wait.cur';        Registry = 'Wait';        SystemId = 32514 }
    [pscustomobject]@{ Source = '精确选择.cur';          Target = 'Crosshair.cur';   Registry = 'Crosshair';   SystemId = 32515 }
    [pscustomobject]@{ Source = '文本选择.cur';          Target = 'IBeam.cur';       Registry = 'IBeam';       SystemId = 32513 }
    [pscustomobject]@{ Source = '手写.cur';              Target = 'NWPen.cur';       Registry = 'NWPen';       SystemId = 32631 }
    [pscustomobject]@{ Source = '不可用.cur';            Target = 'No.cur';          Registry = 'No';          SystemId = 32648 }
    [pscustomobject]@{ Source = '垂直调整大小.cur';      Target = 'SizeNS.cur';      Registry = 'SizeNS';      SystemId = 32645 }
    [pscustomobject]@{ Source = '水平调整大小.cur';      Target = 'SizeWE.cur';      Registry = 'SizeWE';      SystemId = 32644 }
    [pscustomobject]@{ Source = '沿对角线调整大小1.cur'; Target = 'SizeNWSE.cur';    Registry = 'SizeNWSE';    SystemId = 32642 }
    [pscustomobject]@{ Source = '沿对角线调整大小2.cur'; Target = 'SizeNESW.cur';    Registry = 'SizeNESW';    SystemId = 32643 }
    [pscustomobject]@{ Source = '移动.cur';              Target = 'SizeAll.cur';     Registry = 'SizeAll';     SystemId = 32646 }
    [pscustomobject]@{ Source = '候选.cur';              Target = 'UpArrow.cur';     Registry = 'UpArrow';     SystemId = 32516 }
    [pscustomobject]@{ Source = '链接选择.cur';          Target = 'Hand.cur';        Registry = 'Hand';        SystemId = 32649 }
)

function Write-Step {
    param([int]$Number, [string]$Message)
    Write-Host ('[{0}/4] {1}' -f $Number, $Message) -ForegroundColor Cyan
}

try {
    Write-Host ''
    Write-Host '========================================' -ForegroundColor DarkCyan
    Write-Host '       小克鼠标指针一键安装' -ForegroundColor Cyan
    Write-Host '              by：猫屁屁' -ForegroundColor DarkGray
    Write-Host '========================================' -ForegroundColor DarkCyan
    Write-Host ''

    Write-Step 1 '正在检查鼠标指针文件...'
    $missing = @()
    foreach ($cursor in $cursorMap) {
        $sourcePath = Join-Path $sourceDirectory $cursor.Source
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
            $missing += $cursor.Source
        }
    }

    if ($missing.Count -gt 0) {
        foreach ($fileName in $missing) {
            Write-Host ('  [缺少] {0}' -f $fileName) -ForegroundColor Red
        }
        throw ('缺少 {0} 个鼠标指针文件。请把启动脚本、install.ps1 和全部 cur 文件放在同一个文件夹。' -f $missing.Count)
    }

    Write-Step 2 '正在安装鼠标指针文件...'
    New-Item -ItemType Directory -Path $destination -Force | Out-Null

    foreach ($cursor in $cursorMap) {
        $sourcePath = Join-Path $sourceDirectory $cursor.Source
        $targetPath = Join-Path $destination $cursor.Target
        Copy-Item -LiteralPath $sourcePath -Destination $targetPath -Force

        if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
            throw ('复制失败：{0}' -f $cursor.Source)
        }
    }

    Write-Step 3 '正在注册“小克”鼠标指针方案...'
    New-Item -Path $cursorKey -Force | Out-Null
    New-Item -Path $schemeKey -Force | Out-Null
    Set-Item -Path $cursorKey -Value '小克'
    New-ItemProperty -Path $cursorKey -Name 'Scheme Source' -Value 1 -PropertyType DWord -Force | Out-Null

    $schemePaths = New-Object System.Collections.Generic.List[string]
    foreach ($cursor in $cursorMap) {
        $targetPath = Join-Path $destination $cursor.Target
        New-ItemProperty -Path $cursorKey -Name $cursor.Registry -Value $targetPath -PropertyType ExpandString -Force | Out-Null
        $schemePaths.Add($targetPath)
    }

    $schemeValue = $schemePaths -join ','
    New-ItemProperty -Path $schemeKey -Name '小克' -Value $schemeValue -PropertyType ExpandString -Force | Out-Null

    foreach ($cursor in $cursorMap) {
        $expectedPath = Join-Path $destination $cursor.Target
        $actualPath = (Get-ItemProperty -Path $cursorKey -Name $cursor.Registry).$($cursor.Registry)
        if ($actualPath -ne $expectedPath) {
            throw ('注册表验证失败：{0}' -f $cursor.Registry)
        }
    }

    Write-Step 4 '正在立即应用鼠标指针...'
    $nativeCode = @'
using System;
using System.Runtime.InteropServices;

public static class XiaoKeCursorNative
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr LoadImage(
        IntPtr instance,
        string name,
        uint type,
        int width,
        int height,
        uint loadFlags);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool SetSystemCursor(IntPtr cursor, uint cursorId);
}
'@

    Add-Type -TypeDefinition $nativeCode

    $applyFailures = New-Object System.Collections.Generic.List[string]
    foreach ($cursor in $cursorMap) {
        $targetPath = Join-Path $destination $cursor.Target
        $handle = [XiaoKeCursorNative]::LoadImage(
            [IntPtr]::Zero,
            $targetPath,
            2,
            0,
            0,
            0x10)

        if ($handle -eq [IntPtr]::Zero) {
            $applyFailures.Add(('{0}（加载错误 {1}）' -f $cursor.Source, [Runtime.InteropServices.Marshal]::GetLastWin32Error()))
            continue
        }

        if (-not [XiaoKeCursorNative]::SetSystemCursor($handle, [uint32]$cursor.SystemId)) {
            $applyFailures.Add(('{0}（应用错误 {1}）' -f $cursor.Source, [Runtime.InteropServices.Marshal]::GetLastWin32Error()))
        }
    }

    if ($applyFailures.Count -gt 0) {
        throw ('有 {0} 项未能立即应用：{1}' -f $applyFailures.Count, ($applyFailures -join '；'))
    }

    Write-Host ''
    Write-Host '========================================' -ForegroundColor Green
    Write-Host '  安装成功！“小克”鼠标指针已经套上了。' -ForegroundColor Green
    Write-Host '========================================' -ForegroundColor Green
    Write-Host ''
    Write-Host '指针已复制到当前用户目录，移动或删除原文件夹不影响使用。'
    Write-Host '如需恢复：打开“鼠标属性 → 指针”，选择 Windows 默认方案。'
    exit 0
}
catch {
    Write-Host ''
    Write-Host ('安装失败：{0}' -f $_.Exception.Message) -ForegroundColor Red
    Write-Host '没有安装完整，请根据上面的提示检查文件后重试。' -ForegroundColor Yellow
    exit 1
}