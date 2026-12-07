param([string]$IverilogBin = '',[switch]$Video,[string]$Python = 'E:\python311\bin\python.exe',[string[]]$Only = @())
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if (!$IverilogBin) { $IverilogBin = Join-Path (Split-Path $projectRoot -Parent) 'tools\iverilog\bin' }
$iverilog = Join-Path $IverilogBin 'iverilog.exe'
$vvp = Join-Path $IverilogBin 'vvp.exe'
if (!(Test-Path -LiteralPath $iverilog)) { throw 'Pass -IverilogBin to the directory containing iverilog.exe and vvp.exe' }
$cases = [ordered]@{
    window = @('src/edge/edge_window.v','sim/tb_window.sv')
    math = @('src/edge/edge_median.v','src/edge/edge_sobel.v','sim/tb_math.sv')
    canny = @('src/edge/edge_canny_link.v','sim/tb_canny.sv')
    canny_lifecycle = @('src/edge/edge_canny_link.v','sim/tb_canny_lifecycle.sv')
    canny_pipeline = @((Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\edge') -Filter '*.v').FullName) + @('sim/tb_canny_pipeline.sv')
    canny_perf = @('src/edge/edge_canny_link.v','sim/tb_canny_perf.sv')
    canny_copy = @('src/edge/edge_canny_link.v','sim/tb_canny_copy.sv')
    canny_random = @('src/edge/edge_canny_link.v','sim/tb_canny_random.sv')
    sensor_i2c = @('src/cmos_i2c/i2c_timing_ctrl_reg16_dat8_wronly.v','sim/tb_sensor_i2c.sv')
    control = @('src/edge/edge_control.v','sim/tb_control.sv')
    freeze = @('src/axi/axi4_ctrl.v','sim/tb_freeze.sv')
    axi_protocol = @('src/axi/axi4_ctrl.v','sim/tb_axi_protocol.sv')
    reset = @('example_top.v','sim/tb_reset.sv')
    ddr_startup = @('src/axi/axi4_ctrl.v','src/axi/AXI4_AWARMux.v','sim/tb_ddr_startup.sv')
    shape = @('src/edge/edge_shape.v','sim/tb_shape.sv')
    shape_labels = @('src/edge/edge_hud.v','src/edge/edge_shape_caption.v','sim/tb_shape_labels.sv')
    shape_track = @('src/edge/edge_shape_track.v','sim/tb_shape_track.sv')
    mode_transition = @('src/edge/edge_mode_transition.v','sim/tb_mode_transition.sv')
    mode_pipeline = @((Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\edge') -Filter '*.v').FullName) + @('sim/tb_mode_pipeline.sv')
    shape_light = @((Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\edge') -Filter '*.v').FullName) + @('sim/tb_shape_light.sv')
}
if ($Video) { $cases.video = @((Get-ChildItem -LiteralPath (Join-Path $projectRoot 'src\edge') -Filter '*.v').FullName) + @('sim/tb_video.sv') }
foreach ($name in $Only) { if (!$cases.Contains($name)) { throw ('Unknown test group: '+$name) } }
Push-Location $projectRoot
$previousPythonHome = $env:PYTHONHOME
try {
    # Efinity bundles python.exe under python311/bin, with Lib one level up.
    $pythonParent = Split-Path (Split-Path $Python -Parent) -Parent
    if (Test-Path -LiteralPath (Join-Path $pythonParent 'Lib\encodings')) { $env:PYTHONHOME = $pythonParent }
    & $Python 'scripts/canny_reference.py'
    if ($LASTEXITCODE -ne 0) { throw 'Independent Canny reference generation failed' }
    & $Python 'scripts/shape_reference.py'
    if ($LASTEXITCODE -ne 0) { throw 'Independent shape reference generation failed' }
    $logs = @()
    foreach ($entry in $cases.GetEnumerator()) {
        if ($Only.Count -gt 0 -and $entry.Key -notin $Only) { continue }
        & $iverilog -g2012 -s ('tb_'+$entry.Key) -o ('sim/'+$entry.Key+'.vvp') @($entry.Value)
        if ($LASTEXITCODE -ne 0) { throw ('Compile failed: '+$entry.Key) }
        $result = & $vvp ('sim/'+$entry.Key+'.vvp') 2>&1
        $code = $LASTEXITCODE
        $result | Tee-Object -FilePath ('reports/'+$entry.Key+'_test.log')
        if ($code -ne 0 -or !($result -match '^PASS')) { throw ('Simulation failed: '+$entry.Key) }
        $logs += $result
    }
    $logs | Set-Content -Encoding UTF8 'reports\tests_summary.log'
} finally { $env:PYTHONHOME = $previousPythonHome; Pop-Location }
