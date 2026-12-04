#Requires -Version 7.0
<#
安装本仓库验证过的万象简体语法模型；可选自动重新部署小狼毫。
用法：pwsh -File others/script/install-local-grammar.ps1 -Deploy
#>
[CmdletBinding()]
param(
    [string]$UserDir = (Join-Path $PSScriptRoot '../..'),
    [string]$TempRoot = 'D:\codex-temp\rime-local-grammar-install',
    [switch]$Deploy,
    [string]$DeployerPath
)

$ErrorActionPreference = 'Stop'
$UserDir = (Resolve-Path -LiteralPath $UserDir).Path
if (-not (Test-Path -LiteralPath (Join-Path $UserDir 'rime_ice.custom.yaml'))) {
    throw "目标目录缺少 rime_ice.custom.yaml：$UserDir"
}

# 固定模型大小和摘要，避免上游替换 LTS 文件后静默安装不同版本。
$modelName = 'wanxiang-lts-zh-hans.gram'
$modelUrl = 'https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/wanxiang-lts-zh-hans.gram'
$expectedSize = 390786092
$expectedHash = 'e9ddd501b7d536bc5ea1346f8f900ae49a719a05be349e0a17cb27e717143ca5'
$destination = Join-Path $UserDir $modelName

function Test-ModelFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -ne $expectedSize) { return $false }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $expectedHash
}

if ($Deploy) {
    # 部署器使用注册表中的用户目录，先检查，防止部署到了另一个目录。
    $registeredDir = (Get-ItemProperty 'HKCU:\Software\Rime\Weasel' -ErrorAction SilentlyContinue).RimeUserDir
    if ([string]::IsNullOrWhiteSpace($registeredDir)) {
        $registeredDir = Join-Path $env:APPDATA 'Rime'
    }
    $registeredDir = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($registeredDir)).TrimEnd('\', '/')
    if (-not $UserDir.TrimEnd('\', '/').Equals($registeredDir, [StringComparison]::OrdinalIgnoreCase)) {
        throw "小狼毫当前用户目录是 $registeredDir，与目标目录 $UserDir 不同。请先设置正确的用户目录。"
    }
    if (-not $DeployerPath) {
        $server = Get-Process WeaselServer -ErrorAction SilentlyContinue |
            Where-Object Path | Select-Object -First 1
        if ($server) {
            $DeployerPath = Join-Path (Split-Path $server.Path) 'WeaselDeployer.exe'
        }
    }
    if (-not $DeployerPath -or -not (Test-Path -LiteralPath $DeployerPath -PathType Leaf)) {
        throw '找不到 WeaselDeployer.exe。请先启动小狼毫，或用 -DeployerPath 指定部署器完整路径。'
    }
}

if (Test-ModelFile $destination) {
    Write-Host '本地模型大小和 SHA-256 校验通过，跳过下载。'
} else {
    if (Test-Path -LiteralPath $destination) {
        throw "现有模型与本仓库验证的版本不同，请先将 $destination 移到备份目录，再运行本脚本。"
    }
    New-Item -ItemType Directory -Force -Path $TempRoot | Out-Null
    $TempRoot = (Resolve-Path -LiteralPath $TempRoot).Path
    $previousTemp = $env:TEMP
    $previousTmp = $env:TMP
    try {
        $env:TEMP = $TempRoot
        $env:TMP = $TempRoot
        $cachedModel = Join-Path $TempRoot $modelName
        if (-not (Test-ModelFile $cachedModel)) {
            $downloadPath = Join-Path $TempRoot ("$modelName.$([guid]::NewGuid().ToString('N')).download")
            Write-Host '正在下载万象简体模型（约 391 MB）……'
            Invoke-WebRequest -Uri $modelUrl -OutFile $downloadPath -MaximumRetryCount 2
            if (-not (Test-ModelFile $downloadPath)) {
                throw "模型大小或 SHA-256 不匹配，未安装。下载文件保留在 $downloadPath；上游可能已更新 LTS 文件。"
            }
            Move-Item -LiteralPath $downloadPath -Destination $cachedModel -Force
        }
        Copy-Item -LiteralPath $cachedModel -Destination $destination
        Write-Host "模型已安装：$destination"
    } finally {
        $env:TEMP = $previousTemp
        $env:TMP = $previousTmp
    }
}

if ($Deploy) {
    $process = Start-Process -FilePath $DeployerPath -ArgumentList '/deploy' -WindowStyle Hidden -PassThru
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "重新部署失败，退出码：$($process.ExitCode)" }
    Write-Host '小狼毫重新部署完成。切换一下输入法后即可使用。'
} else {
    Write-Host '请执行小狼毫「重新部署」，或再次运行本脚本并加上 -Deploy。'
}
