# Shared paths for the pipeline. Override with the SF_* environment variables.
$SfToolkit = Split-Path $PSScriptRoot -Parent                 # the toolkit folder
$SfRepo    = Split-Path $SfToolkit -Parent                    # folder holding toolkit + translations
if(-not $env:SF_DATA){
  foreach($c in 'translations','SplitFictionNL-translations'){
    $cand = Join-Path $SfRepo $c
    if(Test-Path (Join-Path $cand 'sf_all_nl.tsv')){ $SfData = $cand; break }
  }
} else { $SfData = $env:SF_DATA }
if(-not $SfData){ $SfData = Join-Path $SfRepo 'translations' }
$SfWork  = if($env:SF_WORK) { $env:SF_WORK }  else { Join-Path $SfToolkit 'out' }
$SfPaks  = if($env:SF_PAKS) { $env:SF_PAKS }  else { 'C:\Games\Split Fiction\Split\Content\Paks' }
$SfRetoc = if($env:SF_RETOC){ $env:SF_RETOC } else { Join-Path $SfToolkit 'bin\retoc.exe' }
