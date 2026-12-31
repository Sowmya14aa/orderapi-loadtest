# ==============================================================================
# OrderAPI LoadTest - Full Reproducible BEFORE vs. AFTER Benchmark Runner
# ==============================================================================
# Steps performed automatically:
#   1. Starts an isolated local MySQL 8 instance (does NOT touch your system DB)
#   2. Runs db/01_schema.sql and db/02_seed_orders.sql (10,000 realistic orders)
#   3. Starts the Spring Boot Order Search API on port 8085
#   4. Captures BEFORE EXPLAIN output + runs JMeter for 5, 50, and 100 users
#   5. Runs db/03_add_index.sql (adds ONE composite index)
#   6. Captures AFTER EXPLAIN output + runs the EXACT same JMeter tests
#   7. Generates results/summary.json, comparison_table.md, SVG & PNG charts
#   8. Cleanly stops Spring Boot and the isolated MySQL instance
# ==============================================================================

param(
    [string]$MySqlBin   = "C:\Program Files\MySQL\MySQL Server 8.0\bin",
    [string]$JavaHome   = "C:\Users\ASUS\.gemini\antigravity\scratch\.tools\jdk21\jdk-21.0.13.1+2",
    [string]$JMeterHome = "C:\Users\ASUS\.gemini\antigravity\scratch\.tools\apache-jmeter-5.6.3",
    [string]$PythonExe  = "C:\Users\ASUS\AppData\Local\Programs\Python\Python314\python.exe",
    [int]$MySqlPort     = 3307,
    [int]$ApiPort       = 8085,
    [int]$DurationSec   = 20,
    [int]$ThinkTimeMs   = 50
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$TmpDataDir  = Join-Path $ProjectRoot "mysql_tmp"
$ResultsDir  = Join-Path $ProjectRoot "results"
$JarPath     = Join-Path $ProjectRoot "app\target\orderapi-loadtest-1.0.0.jar"
$JmxPath     = Join-Path $ProjectRoot "jmeter\order_search_load_test.jmx"
$CsvPath     = Join-Path $ProjectRoot "jmeter\search_params.csv"

$env:JAVA_HOME = $JavaHome
$env:PATH = "$JavaHome\bin;$env:PATH"

$mysqldExe = Join-Path $MySqlBin "mysqld.exe"
$mysqlExe  = Join-Path $MySqlBin "mysql.exe"
$mysqlAdminExe = Join-Path $MySqlBin "mysqladmin.exe"
$jmeterBat = Join-Path $JMeterHome "bin\jmeter.bat"
$javaExe   = Join-Path $JavaHome "bin\java.exe"

foreach ($req in @($mysqldExe, $mysqlExe, $jmeterBat, $javaExe, $JarPath, $JmxPath, $CsvPath)) {
    if (-not (Test-Path $req)) {
        throw "Required file not found: $req"
    }
}

# Clean output folders
New-Item -ItemType Directory -Force -Path (Join-Path $ResultsDir "before") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $ResultsDir "after")  | Out-Null
if (Test-Path $TmpDataDir) {
    Remove-Item -Recurse -Force $TmpDataDir
}
New-Item -ItemType Directory -Force -Path $TmpDataDir | Out-Null

$mysqldProc = $null
$apiProc    = $null

function Run-SqlFile([string]$FilePath) {
    $sql = Get-Content -Raw -Path $FilePath
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = $sql | & $mysqlExe --host=127.0.0.1 --port=$MySqlPort --user=root --table 2>&1
    $exit = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($exit -ne 0) {
        $output | Out-Host
        throw "SQL script failed: $FilePath (exit=$exit)"
    }
    return $output
}

function Run-JMeterPhase([string]$PhaseName) {
    $scenarios = @(
        @{ Users = 5;   RampUp = 2 },
        @{ Users = 50;  RampUp = 5 },
        @{ Users = 100; RampUp = 10 }
    )

    # Short warm-up request so JVM JIT / HikariCP connections are initialized
    for ($w = 0; $w -lt 5; $w++) {
        Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/orders/search?email=customer_001@shopmail.test&status=DELIVERED&limit=20" | Out-Null
    }

    foreach ($s in $scenarios) {
        $u = $s.Users
        $r = $s.RampUp
        $jtlOut = Join-Path $ResultsDir "$PhaseName\results_$u.jtl"
        $jLog   = Join-Path $ResultsDir "$PhaseName\jmeter_$u.log"
        if (Test-Path $jtlOut) { Remove-Item $jtlOut -Force }
        if (Test-Path $jLog)   { Remove-Item $jLog   -Force }

        # Write run settings to a temp .properties file to avoid Windows .bat quoting quirks
        $propsFile = Join-Path $TmpDataDir "jmeter_${PhaseName}_$u.properties"
        @"
host=127.0.0.1
port=$ApiPort
threads=$u
rampup=$r
duration=$DurationSec
thinkTimeMs=$ThinkTimeMs
csvFile=$($CsvPath -replace '\\', '/')
"@ | Set-Content -Path $propsFile -Encoding ascii

        Write-Output ">>> [$PhaseName] Running JMeter: $u concurrent users (ramp-up ${r}s, duration ${DurationSec}s, thinkTime ${ThinkTimeMs}ms)..."
        $prev = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $null | & $jmeterBat -n -t "$JmxPath" -q "$propsFile" -l "$jtlOut" -j "$jLog" 2>&1 |
            Where-Object { $_ -notmatch "WindowsPreferences|WindowsReg|Could not open windows registry|StatusConsoleListener" }
        $exit = $LASTEXITCODE
        $ErrorActionPreference = $prev

        if ($exit -ne 0 -or -not (Test-Path $jtlOut)) {
            throw "JMeter failed during $PhaseName ($u users, exit=$exit)"
        }
        $sampleCount = (Get-Content $jtlOut | Measure-Object -Line).Lines - 1
        Write-Output "    Saved $sampleCount samples -> $jtlOut"
    }
}

try {
    Write-Output "=== 1. Initializing isolated MySQL 8 data directory ==="
    $baseDirFwd = "C:/Program Files/MySQL/MySQL Server 8.0"
    $dataDirFwd = ($TmpDataDir -replace '\\', '/')
    $myIniPath  = Join-Path $TmpDataDir "my.ini"
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $mysqldExe --no-defaults --initialize-insecure "--basedir=$baseDirFwd" "--datadir=$dataDirFwd" --console 2>&1 | Out-Null
    $initExit = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    if ($initExit -ne 0 -or -not (Test-Path (Join-Path $TmpDataDir "mysql.ibd"))) {
        throw "mysqld --initialize-insecure failed (exit=$initExit)"
    }

    # Write a minimal my.ini so mysqld needs zero quoted path arguments
    @"
[mysqld]
basedir="$baseDirFwd"
datadir="$dataDirFwd"
port=$MySqlPort
bind-address=127.0.0.1
max_connections=200
"@ | Set-Content -Path $myIniPath -Encoding ascii
    Write-Output "Initialized data dir: $TmpDataDir"

    Write-Output "=== 2. Starting isolated MySQL 8 on port $MySqlPort ==="
    $mysqldOut = Join-Path $TmpDataDir "mysqld_stdout.log"
    $mysqldErr = Join-Path $TmpDataDir "mysqld_stderr.log"
    $mysqldProc = Start-Process -FilePath $mysqldExe -PassThru -NoNewWindow -RedirectStandardOutput $mysqldOut -RedirectStandardError $mysqldErr -ArgumentList @(
        "--defaults-file=`"$myIniPath`"",
        "--console"
    )

    $mysqlReady = $false
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if ($mysqldProc.HasExited) { break }
        $ErrorActionPreference = "Continue"
        & $mysqlAdminExe --host=127.0.0.1 --port=$MySqlPort --user=root --connect-timeout=2 ping 2>&1 | Out-Null
        $pingExit = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        if ($pingExit -eq 0) { $mysqlReady = $true; break }
    }
    if (-not $mysqlReady) {
        if (Test-Path $mysqldErr) { Get-Content $mysqldErr }
        throw "MySQL did not become ready on port $MySqlPort"
    }
    Write-Output "MySQL 8 is UP on 127.0.0.1:$MySqlPort"

    Write-Output "=== 3. Creating schema & seeding 10,000 realistic orders ==="
    Run-SqlFile (Join-Path $ProjectRoot "db\01_schema.sql") | Out-Null
    Run-SqlFile (Join-Path $ProjectRoot "db\02_seed_orders.sql")

    Write-Output "=== 4. Starting Spring Boot Order Search API on port $ApiPort ==="
    $env:SERVER_PORT = "$ApiPort"
    $env:DB_URL      = "jdbc:mysql://127.0.0.1:$MySqlPort/orderapi_db?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC"
    $env:DB_USER     = "root"
    $env:DB_PASSWORD = ""

    $apiOut = Join-Path $TmpDataDir "api_stdout.log"
    $apiErr = Join-Path $TmpDataDir "api_stderr.log"
    $apiProc = Start-Process -FilePath $javaExe -PassThru -NoNewWindow -RedirectStandardOutput $apiOut -RedirectStandardError $apiErr -ArgumentList @(
        "-jar", "`"$JarPath`""
    )

    $apiReady = $false
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/health" -TimeoutSec 2
            if ($health.status -eq "UP") { $apiReady = $true; break }
        } catch { }
    }
    if (-not $apiReady) {
        if (Test-Path $apiErr) { Get-Content $apiErr }
        throw "Spring Boot API did not start on port $ApiPort"
    }
    $stats = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/orders/stats"
    Write-Output "Spring Boot API is UP | totalOrders = $($stats.totalOrders)"

    Write-Output "=== 5. BEFORE Optimization: Capturing EXPLAIN & running JMeter ==="
    $explainBefore = Run-SqlFile (Join-Path $ProjectRoot "db\05_explain_queries.sql")
    $explainBefore | Out-File -FilePath (Join-Path $ResultsDir "before\explain_before.txt") -Encoding utf8
    Run-JMeterPhase "before"

    Write-Output "=== 6. Adding ONE composite index (db/03_add_index.sql) ==="
    Run-SqlFile (Join-Path $ProjectRoot "db\03_add_index.sql")

    Write-Output "=== 7. AFTER Optimization: Capturing EXPLAIN & running JMeter ==="
    $explainAfter = Run-SqlFile (Join-Path $ProjectRoot "db\05_explain_queries.sql")
    $explainAfter | Out-File -FilePath (Join-Path $ResultsDir "after\explain_after.txt") -Encoding utf8
    Run-JMeterPhase "after"

    Write-Output "=== 8. Generating Comparison Table & Charts ==="
    & $PythonExe (Join-Path $ProjectRoot "scripts\generate_report.py")
    if ($LASTEXITCODE -ne 0) { throw "generate_report.py failed" }

    & (Join-Path $ProjectRoot "scripts\generate_chart.ps1") -ProjectRoot $ProjectRoot
    if ($LASTEXITCODE -ne 0) { throw "generate_chart.ps1 failed" }

    Write-Output "=== COMPLETE! Comparison Table ==="
    Get-Content (Join-Path $ResultsDir "comparison_table.md")
}
finally {
    if ($apiProc -and -not $apiProc.HasExited) {
        Stop-Process -Id $apiProc.Id -Force -ErrorAction SilentlyContinue
        Write-Output "Stopped Spring Boot API."
    }
    if ($mysqldProc -and -not $mysqldProc.HasExited) {
        $ErrorActionPreference = "Continue"
        & $mysqlAdminExe --host=127.0.0.1 --port=$MySqlPort --user=root --connect-timeout=2 shutdown 2>&1 | Out-Null
        Start-Sleep -Seconds 2
        if (-not $mysqldProc.HasExited) {
            Stop-Process -Id $mysqldProc.Id -Force -ErrorAction SilentlyContinue
        }
        Write-Output "Stopped isolated MySQL 8."
    }
    # Clean up temporary MySQL data directory
    if (Test-Path $TmpDataDir) {
        Remove-Item -Recurse -Force $TmpDataDir -ErrorAction SilentlyContinue
    }
}
