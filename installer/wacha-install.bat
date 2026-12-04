@echo off
rem ======================================================================
rem  Wacha Minecraft installer / updater (Windows)
rem
rem  Double-click this file. It will:
rem    1. find Java (or download a portable Temurin JRE, no admin needed)
rem    2. install Fabric Loader into the official Minecraft Launcher
rem    3. add a launcher profile with its own game folder
rem    4. install / update all mods with packwiz
rem  Run it again whenever the server's mods are updated.
rem
rem  If this file is placed in a Prism Launcher instance folder, only
rem  step 1 and 4 are done for that instance.
rem
rem  The real work is the PowerShell script after the PS start marker
rem  line below. Lines above that marker must stay ASCII only.
rem ======================================================================
setlocal
set "WACHA_SELF=%~f0"
set "WACHA_DIR=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:WACHA_SELF,[Text.Encoding]::UTF8); iex $s.Substring($s.IndexOf('#'+'#PSSTART'))"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%

##PSSTART
# ---------------------------------------------------------------------
#  ここから下は PowerShell(Windows 標準の 5.1 で動作)
# ---------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

# ===== 設定(変更はここだけ) =====
$PackUrl      = 'https://raw.githubusercontent.com/wacha-minecraft/mc-config-pack/main/pack.toml'
$ProfileKey   = 'wacha-minecraft'
$ProfileName  = '和茶鯖'
$ProfileIcon  = 'Crafting_Table'
$JavaFeature  = 21
$BootstrapUrl = 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar'
$JreUrl       = "https://api.adoptium.net/v3/binary/latest/$JavaFeature/ga/windows/x64/jre/hotspot/normal/eclipse"
$ToolDir      = Join-Path $env:LOCALAPPDATA 'WachaMinecraft'
$McDir        = Join-Path $env:APPDATA '.minecraft'
$GameDir      = Join-Path $env:APPDATA '.wacha-minecraft'
# 終了コード: 0=成功 1=Java 2=ダウンロード 3=packwiz 4=ランチャー/プロファイル

function Fail([int]$code, [string]$msg) {
    $e = New-Object Exception $msg
    $e.Data['WachaCode'] = $code
    throw $e
}
function Step([string]$msg) { Write-Host ''; Write-Host "== $msg" -ForegroundColor Cyan }
function Info([string]$msg) { Write-Host "   $msg" }
function Warn([string]$msg) { Write-Host "   [注意] $msg" -ForegroundColor Yellow }
$Utf8NoBom = New-Object Text.UTF8Encoding $false

function Get-File([string]$url, [string]$dest) {
    $tmp = "$dest.part"
    try {
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing
    } catch {
        Remove-Item -Force -ErrorAction SilentlyContinue $tmp
        Fail 2 "ダウンロードに失敗しました: $url`n   インターネット接続を確認して、もう一度実行してください。($($_.Exception.Message))"
    }
    Move-Item -Force $tmp $dest
}

function Get-Text([string]$url) {
    try {
        $r = Invoke-WebRequest -Uri $url -UseBasicParsing
        if ($r.Content -is [byte[]]) { return [Text.Encoding]::UTF8.GetString($r.Content) }
        return [string]$r.Content
    } catch {
        Fail 2 "ダウンロードに失敗しました: $url`n   インターネット接続を確認して、もう一度実行してください。($($_.Exception.Message))"
    }
}

function Get-JavaMajor([string]$exe) {
    if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { return 0 }
    try {
        $psi = New-Object Diagnostics.ProcessStartInfo
        $psi.FileName = $exe
        $psi.Arguments = '-version'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardOutput = $true
        $p = [Diagnostics.Process]::Start($psi)
        $out = $p.StandardError.ReadToEnd() + $p.StandardOutput.ReadToEnd()
        $p.WaitForExit()
        if ($out -match 'version "(\d+)(?:\.(\d+))?') {
            $major = [int]$Matches[1]
            if ($major -eq 1 -and $Matches[2]) { $major = [int]$Matches[2] }  # 1.8 形式
            return $major
        }
    } catch {}
    return 0
}

function Find-PortableJava {
    $root = Join-Path $ToolDir 'java'
    if (-not (Test-Path -LiteralPath $root)) { return $null }
    $exe = Get-ChildItem -LiteralPath $root -Recurse -Filter 'java.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1
    if ($exe) { return $exe.FullName }
    return $null
}

function Resolve-Java {
    $candidates = @()
    $candidates += Find-PortableJava
    if ($env:JAVA_HOME) { $candidates += (Join-Path $env:JAVA_HOME 'bin\java.exe') }
    $cmd = Get-Command java.exe -ErrorAction SilentlyContinue
    if ($cmd) { $candidates += $cmd.Source }
    foreach ($c in $candidates) {
        if (-not $c) { continue }
        $v = Get-JavaMajor $c
        if ($v -ge 17) { Info "Java $v を使用します: $c"; return $c }
    }

    Info "Java $JavaFeature が見つからないため、このPC専用の Java を取得します(約50MB、管理者権限は不要です)。"
    New-Item -ItemType Directory -Force -Path $ToolDir | Out-Null
    $zip = Join-Path $ToolDir 'jre.zip'
    $dest = Join-Path $ToolDir 'java'
    Get-File $JreUrl $zip
    if (Test-Path -LiteralPath $dest) { Remove-Item -Recurse -Force -LiteralPath $dest }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (Test-Path -LiteralPath $tar) {
        & $tar -xf $zip -C $dest
        if ($LASTEXITCODE -ne 0) { Fail 1 'Java の展開に失敗しました。' }
    } else {
        Expand-Archive -LiteralPath $zip -DestinationPath $dest -Force
    }
    Remove-Item -Force -ErrorAction SilentlyContinue $zip
    $java = Find-PortableJava
    if (-not $java -or (Get-JavaMajor $java) -lt 17) {
        Fail 1 "Java の準備に失敗しました。`n   手動で Java $JavaFeature をインストールしてから、もう一度実行してください: https://adoptium.net/ja/temurin/releases/?version=$JavaFeature"
    }
    Info "Java を用意しました: $java"
    return $java
}

function Find-PrismInstance([string]$dir) {
    # bat の場所、またはその1つ上に instance.cfg があれば Prism/MultiMC のインスタンス
    foreach ($d in @($dir, (Split-Path -Parent $dir))) {
        if ($d -and (Test-Path -LiteralPath (Join-Path $d 'instance.cfg'))) { return $d }
    }
    return $null
}

function Read-PackVersions {
    $toml = Get-Text $PackUrl
    $mc = if ($toml -match '(?m)^\s*minecraft\s*=\s*"([^"]+)"') { $Matches[1] } else { $null }
    $fabric = if ($toml -match '(?m)^\s*fabric\s*=\s*"([^"]+)"') { $Matches[1] } else { $null }
    if (-not $mc -or -not $fabric) { Fail 2 "pack.toml から Minecraft/Fabric のバージョンを読み取れませんでした: $PackUrl" }
    return @{ Minecraft = $mc; Fabric = $fabric }
}

function Wait-LauncherClosed {
    $names = 'MinecraftLauncher', 'Minecraft'
    if (-not (Get-Process -Name $names -ErrorAction SilentlyContinue)) { return }
    Warn 'Minecraft Launcher が起動しています。設定が上書きされないよう、ランチャーを閉じてください。'
    Read-Host '   閉じたら Enter キーを押してください' | Out-Null
    if (Get-Process -Name $names -ErrorAction SilentlyContinue) {
        Fail 4 'Minecraft Launcher がまだ起動しています。ランチャーを終了してから、もう一度実行してください。'
    }
}

function Install-Fabric([hashtable]$ver) {
    $url = "https://meta.fabricmc.net/v2/versions/loader/$($ver.Minecraft)/$($ver.Fabric)/profile/json"
    $text = Get-Text $url
    $id = ($text | ConvertFrom-Json).id
    if (-not $id) { Fail 2 "Fabric のバージョン情報を取得できませんでした: $url" }
    $vdir = Join-Path $McDir "versions\$id"
    New-Item -ItemType Directory -Force -Path $vdir | Out-Null
    [IO.File]::WriteAllText((Join-Path $vdir "$id.json"), $text, $Utf8NoBom)
    $jar = Join-Path $vdir "$id.jar"
    if (-not (Test-Path -LiteralPath $jar)) { New-Item -ItemType File -Path $jar | Out-Null }  # 公式インストーラと同じ空の jar
    Info "Fabric Loader $($ver.Fabric)(Minecraft $($ver.Minecraft))を導入しました: $id"
    return $id
}

function Get-JavaArgs {
    try {
        $gb = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB
        if ($gb -ge 7.5) {
            return '-Xmx4G -XX:+UnlockExperimentalVMOptions -XX:+UseG1GC -XX:G1NewSizePercent=20 -XX:G1ReservePercent=20 -XX:MaxGCPauseMillis=50 -XX:G1HeapRegionSize=32M'
        }
    } catch {}
    return $null
}

function Set-LauncherProfile([string]$versionId) {
    $files = @('launcher_profiles.json', 'launcher_profiles_microsoft_store.json') |
        ForEach-Object { Join-Path $McDir $_ } | Where-Object { Test-Path -LiteralPath $_ }
    if (-not $files) {
        Fail 4 "Minecraft Launcher の設定が見つかりません($McDir)。`n   Minecraft Launcher をインストールして一度起動・ログインしてから、もう一度実行してください。"
    }
    $now = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'")
    $javaArgs = Get-JavaArgs
    foreach ($f in $files) {
        Copy-Item -LiteralPath $f -Destination "$f.wacha-backup" -Force
        try {
            $json = [IO.File]::ReadAllText($f) | ConvertFrom-Json
        } catch {
            Fail 4 "ランチャー設定ファイルを読み込めませんでした: $f"
        }
        if (-not $json.profiles) { $json | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]@{}) -Force }
        $old = $json.profiles.$ProfileKey
        $p = [ordered]@{
            name          = $ProfileName
            type          = 'custom'
            created       = $(if ($old -and $old.created) { $old.created } else { $now })
            lastUsed      = $now
            lastVersionId = $versionId
            gameDir       = $GameDir
            icon          = $ProfileIcon
        }
        # 参加者が自分で変えたメモリ設定は残す
        if ($old -and $old.javaArgs) { $p.javaArgs = $old.javaArgs } elseif ($javaArgs) { $p.javaArgs = $javaArgs }
        if ($old -and $old.javaDir) { $p.javaDir = $old.javaDir }
        $json.profiles | Add-Member -NotePropertyName $ProfileKey -NotePropertyValue ([pscustomobject]$p) -Force
        [IO.File]::WriteAllText($f, ($json | ConvertTo-Json -Depth 64), $Utf8NoBom)
        Info "ランチャーにプロファイル「$ProfileName」を登録しました: $(Split-Path -Leaf $f)"
    }
}

function Sync-Mods([string]$java, [string]$dir) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $boot = Join-Path $dir 'packwiz-installer-bootstrap.jar'
    if (-not (Test-Path -LiteralPath $boot)) { Get-File $BootstrapUrl $boot }
    Push-Location -LiteralPath $dir
    try {
        # 出力をログにも残すため 2>&1 で受ける(PS 5.1 では Stop のままだと stderr で止まる)
        $ErrorActionPreference = 'Continue'
        & $java -jar $boot -g -s client $PackUrl 2>&1 | ForEach-Object { Write-Host "   $_" }
        $rc = $LASTEXITCODE
    } finally { $ErrorActionPreference = 'Stop'; Pop-Location }
    if ($rc -ne 0) {
        Fail 3 "MOD の導入に失敗しました(packwiz 終了コード $rc)。`n   時間をおいて再実行しても直らない場合は、運営にログを送ってください: $(Join-Path $ToolDir 'install.log')"
    }
}

# ===== メイン =====
$exitCode = 0
New-Item -ItemType Directory -Force -Path $ToolDir | Out-Null
try { Start-Transcript -Path (Join-Path $ToolDir 'install.log') -Append | Out-Null } catch {}
try {
    Write-Host "和茶鯖 導入・更新ツール" -ForegroundColor Green
    $here = ([string]$env:WACHA_DIR).TrimEnd('\')
    $prism = Find-PrismInstance $here

    Step '1/4 Java の確認'
    $java = Resolve-Java

    if ($prism) {
        Info "Prism Launcher のインスタンスとして実行します: $prism"
        $target = @('.minecraft', 'minecraft') | ForEach-Object { Join-Path $prism $_ } |
            Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (-not $target) { $target = Join-Path $prism '.minecraft' }
        $mmc = Join-Path $prism 'mmc-pack.json'
        if ((Test-Path -LiteralPath $mmc) -and -not (Select-String -LiteralPath $mmc -SimpleMatch 'net.fabricmc.fabric-loader' -Quiet)) {
            Warn 'このインスタンスには Fabric Loader が入っていないようです。Prism の「バージョン」画面で Fabric を追加してください。'
        }
        Step '2/4 Fabric の導入 … Prism 側で管理するため省略'
        Step '3/4 プロファイルの登録 … Prism 側で管理するため省略'
    } else {
        $ver = Read-PackVersions
        $target = $GameDir
        Step '2/4 Fabric Loader の導入'
        if (-not (Test-Path -LiteralPath $McDir)) {
            Fail 4 "Minecraft Launcher が見つかりません($McDir)。`n   Minecraft Launcher をインストールして一度起動・ログインしてから、もう一度実行してください。"
        }
        Wait-LauncherClosed
        $versionId = Install-Fabric $ver
        Step '3/4 ランチャーへのプロファイル登録'
        Set-LauncherProfile $versionId
        $opt = Join-Path $GameDir 'options.txt'
        if (-not (Test-Path -LiteralPath $opt)) {
            New-Item -ItemType Directory -Force -Path $GameDir | Out-Null
            [IO.File]::WriteAllText($opt, "lang:ja_jp`r`n", $Utf8NoBom)  # 初回のみ日本語表示にする
        }
    }

    Step '4/4 MOD の導入・更新'
    Info "導入先: $target"
    Sync-Mods $java $target

    Write-Host ''
    Write-Host '完了しました。' -ForegroundColor Green
    if ($prism) {
        Write-Host '   Prism Launcher からこのインスタンスを起動してください。'
    } else {
        Write-Host "   Minecraft Launcher を開き、左下のプロファイルで「$ProfileName」を選んで「プレイ」を押してください。"
    }
    Write-Host '   サーバーの MOD が更新されたときは、このファイルをもう一度実行してください。'
} catch {
    Write-Host ''
    $code = $_.Exception.Data['WachaCode']
    if ($code) {
        $exitCode = [int]$code
        Write-Host "エラー: $($_.Exception.Message)" -ForegroundColor Red
    } else {
        $exitCode = 9
        Write-Host "予期しないエラーが発生しました: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "   運営にログを送ってください: $(Join-Path $ToolDir 'install.log')"
    }
} finally {
    try { Stop-Transcript | Out-Null } catch {}
}
exit $exitCode
