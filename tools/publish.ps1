# 统一发布入口（所有 DST-Arknights mod 项目共用）
#
# 源枢项目可直接运行；其他 mod 通过各自的薄代理调用本入口。
#
# 用法:
#   pwsh ./tools/publish.ps1 -Bump patch
#   pwsh ./tools/publish.ps1 -Bump patch -ChangelogFile ./temp/release-notes.md [-Upload] [-ChangelogCount 1] [-SteamAccount <acct>]
#   pwsh ./tools/publish.ps1 -UploadOnly [-ChangelogCount 3] [-SteamAccount <acct>] [-DryRun]
#   pwsh ./tools/publish.ps1 patch
#   pwsh ./tools/publish.ps1 -Bump patch -New
#   pwsh ./tools/publish.ps1 major -New
#   pwsh ./tools/publish.ps1 -Bump minor -DryRun
#   pwsh ./tools/publish.ps1 -Bump major -SkipChecks
#
# 参数:
#   -ProjectRoot 目标项目根目录（由其他 mod 的薄代理传入）
#   -ProjectConfig 目标项目内嵌的差异化配置（由薄代理传入）
#     SteamDescriptionMarkdown / SteamDescriptionOutput 均使用相对路径数组，输入与输出按顺序一一对应
#   -Bump       版本升级类型: patch（补丁）, minor（次版本）, major（主版本）
#   -ChangelogFile 当前会话提供的 UTF-8 双语更新摘要正文；指定后不调用 AI
#   -New        首次发布：跳过 AI 更新记录、记录校验和 description 更新，仍执行版本递增
#   -DistOnly       仅生成本地 dist
#   -UploadOnly     仅上传现有 dist/ 与最近 N 个版本 changelog 到 Steam 工坊
#   -Upload         完整发布后顺带上传工坊（默认不上传，需显式指定）
#   -ChangelogCount 上传时包含的最近版本数量（默认 1）
#   -SteamAccount   SteamCMD 登录账号（可选，默认读 STEAM_WORKSHOP_USER，无需密码）
#   -SkipChecks     跳过依赖检查
#   -DryRun     试运行：仅显示将执行的操作，不做实际修改

param(
    [string]$ProjectRoot,

    [hashtable]$ProjectConfig = @{},

    [Parameter(ParameterSetName = 'Publish', Mandatory = $true, Position = 0)]
    [ValidateSet('patch', 'minor', 'major')]
    [string]$Bump,

    [Parameter(ParameterSetName = 'Publish')]
    [switch]$New,

    [Parameter(ParameterSetName = 'DistOnly', Mandatory = $true)]
    [switch]$DistOnly,

    [Parameter(ParameterSetName = 'UploadOnly', Mandatory = $true)]
    [switch]$UploadOnly,

    [Parameter(ParameterSetName = 'Publish')]
    [switch]$Upload,

    [Parameter(ParameterSetName = 'Publish')]
    [Parameter(ParameterSetName = 'UploadOnly')]
    [ValidateRange(1, 20)]
    [int]$ChangelogCount = 1,

    [Parameter(ParameterSetName = 'Publish')]
    [Parameter(ParameterSetName = 'UploadOnly')]
    [string]$SteamAccount,

    [switch]$SkipChecks,

    [switch]$DryRun,

    [Parameter(ParameterSetName = 'Publish')]
    [ValidateNotNullOrEmpty()]
    [string]$ChangelogFile
)

$ErrorActionPreference = 'Stop'

# 统一控制台与原生命令的编码为 UTF-8。
# Windows PowerShell 5.1 默认按系统 ANSI 代码页（中文系统为 936）解码原生命令输出，
# 会把 git 的 UTF-8 中文提交信息解码成乱码（例: 注释掉 -> 娉ㄩ噴鎺?）。
# 显式切到 UTF-8 后，脚本捕获与打印的中文都保持正常。
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try { [Console]::InputEncoding = [System.Text.Encoding]::UTF8 } catch { }
$OutputEncoding = [System.Text.Encoding]::UTF8

# 导入编排模块（始终从源枢自身的 tools/publish/ 目录加载）
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$publishDir = Join-Path $scriptDir 'publish'
$modulePath = Join-Path $publishDir 'publish.psm1'
if (-not (Test-Path $modulePath)) {
    Write-Error "未找到发布模块: $modulePath"
    exit 1
}

# 目标项目根目录
if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
    $ProjectRoot = Join-Path $scriptDir '..'
}
$projectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not (Test-Path (Join-Path $projectRoot 'modinfo.lua'))) {
    Write-Error "目标目录未找到 modinfo.lua，请指定 DST mod 项目根目录。"
    Write-Error "目标目录: $projectRoot"
    exit 1
}

Import-Module $modulePath -Force

# 源枢自身的差异化配置也直接放在唯一入口中。
$packageRoot = (Resolve-Path (Join-Path $scriptDir '..')).Path
if ($ProjectConfig.Count -eq 0 -and $projectRoot -eq $packageRoot) {
    $ProjectConfig = @{
        GitFiles       = @('modinfo.lua', 'CHANGELOG.md', 'docs/ark_item_enhanced_table.md')
        PrePublishHook = 'tools/publish-hook.ps1'
        WorkshopId     = '3677284770'
    }
}

# 执行
if ($DistOnly) {
    Publish-Mod -ProjectRoot $projectRoot -ProjectConfig $ProjectConfig -DistOnly -DryRun:$DryRun
}
elseif ($UploadOnly) {
    $uploadArgs = @{ ChangelogCount = $ChangelogCount }
    if (-not [string]::IsNullOrWhiteSpace($SteamAccount)) {
        $uploadArgs.SteamAccount = $SteamAccount
    }
    Publish-Mod -ProjectRoot $projectRoot -ProjectConfig $ProjectConfig -UploadOnly -DryRun:$DryRun @uploadArgs
}
else {
    $changelogArgs = @{}
    if ($PSBoundParameters.ContainsKey('ChangelogFile')) {
        $changelogArgs.ChangelogFile = $ChangelogFile
    }
    if (-not [string]::IsNullOrWhiteSpace($SteamAccount)) {
        $changelogArgs.SteamAccount = $SteamAccount
    }
    Publish-Mod -ProjectRoot $projectRoot -ProjectConfig $ProjectConfig -Bump $Bump -New:$New -Upload:$Upload -ChangelogCount $ChangelogCount -SkipChecks:$SkipChecks -DryRun:$DryRun @changelogArgs
}
