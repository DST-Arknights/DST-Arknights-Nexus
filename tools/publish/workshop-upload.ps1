# Steam 创意工坊上传模块（跨 DST mod 项目可复用）
#
# 只更新两项内容：
#   1. contentfolder = dist/
#   2. changenote    = CHANGELOG.md 最近 N 个版本（默认 1 个；漏发时可传 -ChangelogCount 3）
# 不写入 title / description / previewfile / visibility，避免覆盖工坊页面上的人工编辑。
#
# 认证约定：
#   使用 SteamCMD 本地缓存的登录态，不在脚本或命令行中保存/传递密码。
#   首次使用或登录态失效时，请由用户在终端自行执行一次：
#     <steamcmd.exe> +login <Steam账号>

function Get-SteamCmdPath {
    $cmd = Get-Command steamcmd -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    $localFallback = Join-Path $env:LOCALAPPDATA 'DST-Mod-Downloader\steamcmd\steamcmd.exe'
    if (Test-Path -LiteralPath $localFallback -PathType Leaf) {
        return $localFallback
    }
    throw "[阻断] 未找到 steamcmd.exe（已检查 PATH 与 $localFallback）。"
}

function ConvertTo-VdfString {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text,

        [switch]$KeepNewlines
    )

    $normalized = $Text -replace "`r`n", "`n" -replace "`r", "`n"
    $escaped = $normalized.Replace('\', '\\').Replace('"', '\"')
    if (-not $KeepNewlines) {
        $escaped = $escaped.Replace("`n", '\n')
    }
    return $escaped
}

function Get-WorkshopChangeNote {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ChangelogPath,

        [ValidateRange(1, 20)]
        [int]$Count = 1
    )

    $entries = @(Get-ChangelogVersionEntries -ChangelogPath $ChangelogPath -MaxCount $Count)
    if ($entries.Count -eq 0) {
        throw "[阻断] 未能从 CHANGELOG.md 读取到任何版本更新记录: $ChangelogPath"
    }

    $blocks = foreach ($entry in $entries) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add("v$($entry.Version) ($($entry.Date))")
        if ($entry.ZhItems.Count -gt 0) {
            foreach ($item in $entry.ZhItems) {
                $lines.Add("- $item")
            }
        }
        if ($entry.ZhItems.Count -gt 0 -and $entry.EnItems.Count -gt 0) {
            $lines.Add('---')
        }
        if ($entry.EnItems.Count -gt 0) {
            foreach ($item in $entry.EnItems) {
                $lines.Add("- $item")
            }
        }
        $lines -join "`n"
    }

    return ($blocks -join "`n`n")
}

function Invoke-WorkshopUpload {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ProjectRoot,

        [Parameter(Mandatory = $true)]
        [string]$WorkshopId,

        [ValidateRange(1, 20)]
        [int]$ChangelogCount = 1,

        [string]$SteamAccount,

        [switch]$DryRun
    )

    if ([string]::IsNullOrWhiteSpace($WorkshopId) -or $WorkshopId -notmatch '^\d+$') {
        throw "[阻断] 无效的 WorkshopId: '$WorkshopId'（请在项目 publish.ps1 配置数字 ID）。"
    }

    $distDir = Join-Path $ProjectRoot 'dist'
    $distModinfo = Join-Path $distDir 'modinfo.lua'
    if (-not (Test-Path -LiteralPath $distModinfo -PathType Leaf)) {
        throw "[阻断] 未找到 dist/modinfo.lua，请先完成发布构建: $distModinfo"
    }

    $changelogPath = Join-Path $ProjectRoot 'CHANGELOG.md'
    $changeNote = Get-WorkshopChangeNote -ChangelogPath $changelogPath -Count $ChangelogCount
    $contentFolder = (Resolve-Path -LiteralPath $distDir).Path

    $vdfContent = @"
"workshopitem"
{
	"appid"		"322330"
	"publishedfileid"		"$WorkshopId"
	"contentfolder"		"$(ConvertTo-VdfString -Text $contentFolder)"
	"changenote"		"$(ConvertTo-VdfString -Text $changeNote -KeepNewlines)"
}
"@

    $tempDir = Join-Path $ProjectRoot 'temp'
    if (-not (Test-Path -LiteralPath $tempDir -PathType Container)) {
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    }
    $vdfPath = Join-Path $tempDir "workshop-upload-$WorkshopId.vdf"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($vdfPath, $vdfContent + "`n", $utf8NoBom)

    $account = if (-not [string]::IsNullOrWhiteSpace($SteamAccount)) {
        $SteamAccount
    }
    elseif (-not [string]::IsNullOrWhiteSpace($env:STEAM_WORKSHOP_USER)) {
        $env:STEAM_WORKSHOP_USER
    }
    else {
        $null
    }

    if ($DryRun) {
        Write-Host "`n[试运行]  已生成 Workshop 上传 VDF: $vdfPath" -ForegroundColor Cyan
        Write-Host $vdfContent
        $displayAccount = if ($account) { $account } else { '<Steam账号>' }
        Write-Host "[试运行]  实际将执行: steamcmd.exe +login $displayAccount +workshop_build_item `"$vdfPath`" +quit" -ForegroundColor Cyan
        return
    }

    $steamCmd = Get-SteamCmdPath
    if ([string]::IsNullOrWhiteSpace($account)) {
        throw "[阻断] 缺少 Steam 账号。请传 -SteamAccount <账号> 或设置环境变量 STEAM_WORKSHOP_USER（无需提供密码；首次需自行在终端交互登录一次缓存令牌）。"
    }

    Write-Host "`n[上传]  使用 SteamCMD 上传工坊条目 $WorkshopId（仅更新 dist/ 与最近 $ChangelogCount 个版本更新说明）..." -ForegroundColor Yellow
    $output = & $steamCmd +login $account +workshop_build_item $vdfPath +quit 2>&1
    $exitCode = $LASTEXITCODE
    $outputText = ($output | ForEach-Object { "$_" }) -join "`n"
    Write-Host $outputText

    if ($exitCode -ne 0 -or $outputText -match 'ERROR!|FAILED|Invalid Password|Two-factor code mismatch|Login Failure|Rate Limit') {
        throw "[阻断] SteamCMD 上传失败（exit=$exitCode）。若为登录态失效，请自行在终端执行一次：`n  `"$steamCmd`" +login $account`n完成令牌登录缓存后重试。VDF 保留于: $vdfPath"
    }
    if ($outputText -notmatch 'Committing update\.\.\.Success\.|Success\. Published file') {
        throw "[阻断] 未检测到 SteamCMD 成功回执（'Committing update...Success.'），请核查上方输出。VDF 保留于: $vdfPath"
    }

    Remove-Item -LiteralPath $vdfPath -Force -ErrorAction SilentlyContinue
    Write-Host "[完成]  工坊条目 $WorkshopId 上传成功！" -ForegroundColor Green
}
