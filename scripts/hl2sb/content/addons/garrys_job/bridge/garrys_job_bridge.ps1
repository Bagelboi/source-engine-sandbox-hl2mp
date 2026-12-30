# Garry's Job bridge: a small HTTP helper on this computer only. It exists because
# the game's Lua cannot do these things itself (see ..\PENDING-LUA.md).
#   POST /speech {voice,text}   queues a WAV, answers {id,status}
#   GET  /speech/<id>           {status: pending|done|failed, error, engine, note, loading}
#   GET  /a/<id>.wav            the WAV (no header needed: the game's audio loader sends none)
#   PUT/GET/DELETE /doc/<name>  a mailbox in memory for long texts
# Everything but the WAV needs the header X-GJ-Bridge, which a web page cannot send
# to another origin without a preflight, and no CORS header is ever answered.
#
# Voices: the backend of bridge_config.json, then the engines of "fallback". The
# paid ones (deepinfra, openai) are only used when chosen as the backend.
# OpenAI's tts-1, tts-1-hd and gpt-4o-mini-tts are reported to shut down on
# January 6, 2027, so no OpenAI speech model is built in. JSON cannot hold
# comments: put a current model in bridge_config.json under openai.model.
param([string]$Config = (Join-Path $PSScriptRoot 'bridge_config.json'))

$ErrorActionPreference = 'Stop'
# or a byte order mark may be sent to the workers
try { [Console]::InputEncoding = New-Object Text.UTF8Encoding($false) } catch {}
$cfg = Get-Content -LiteralPath $Config -Raw -Encoding UTF8 | ConvertFrom-Json
$port = [int]$cfg.port
$known = @('kitten', 'piper', 'espeak', 'sapi', 'deepinfra', 'openai')
$backend = [string]$cfg.backend
if ($known -notcontains $backend) { throw "unknown backend '$backend'" }
$maxRestarts = [int]$cfg.max_restarts

# the chosen one first, then the free ones in the configured order
$chain = @($backend)
foreach ($name in @($cfg.fallback)) {
	if ($known -contains $name -and $name -ne 'deepinfra' -and $name -ne 'openai' -and $chain -notcontains $name) {
		$chain += [string]$name
	}
}

$temp = Join-Path ([IO.Path]::GetTempPath()) 'garrys_job_bridge'
New-Item -ItemType Directory -Force $temp | Out-Null
# leftovers of an earlier run: only files with the names made here
Get-ChildItem -LiteralPath $temp -File | Where-Object { $_.Name -match '^gj_[0-9a-f]{32}\.(wav|txt)$' } |
	Remove-Item -Force -ErrorAction SilentlyContinue

$MaxDoc = 256KB
$MaxSpeech = 8KB
$docs = @{}
$jobs = @{}
$queue = New-Object System.Collections.Queue
$script:active = $null
$script:note = ''
$engines = @{}
foreach ($name in $known) { $engines[$name] = @{ failures = 0; disabled = ''; process = $null; ready = $false } }

function Expand-ConfigPath([string]$path) {
	$path = [Environment]::ExpandEnvironmentVariables($path)
	if ($path -and -not [IO.Path]::IsPathRooted($path)) { $path = Join-Path $PSScriptRoot $path }
	return $path
}

function Get-ApiKey([string]$provider) {
	$file = Join-Path (Split-Path $PSScriptRoot -Parent) 'garrys_job_keys.cfg'
	if (-not (Test-Path -LiteralPath $file)) { return $null }
	foreach ($line in Get-Content -LiteralPath $file) {
		if ($line -match '^\s*(\w+)\s*=\s*(\S+)\s*$' -and $Matches[1] -eq $provider) { return $Matches[2] }
	}
	return $null
}

function Get-EspeakPath {
	$exe = Expand-ConfigPath $cfg.espeak.path
	if ($exe -and (Test-Path -LiteralPath $exe)) { return $exe }
	$found = Get-Command 'espeak-ng.exe' -ErrorAction SilentlyContinue
	if ($found) { return $found.Source }
	return $null
}

# '' when the engine looks usable, else why not
function Get-Problem([string]$name) {
	if ($engines[$name].disabled) { return $engines[$name].disabled }
	switch ($name) {
		'kitten' {
			if (-not (Test-Path -LiteralPath (Expand-ConfigPath $cfg.kitten.python))) { return 'no Python at kitten.python' }
			if ([string]$cfg.kitten.model -notmatch '^[A-Za-z0-9._/-]+$') { return 'bad kitten.model' }
		}
		'piper' {
			if (-not (Test-Path -LiteralPath (Expand-ConfigPath $cfg.piper.path))) { return 'piper.exe not found' }
			$model = Expand-ConfigPath $cfg.piper.model
			if (-not (Test-Path -LiteralPath $model)) { return 'piper voice model not found' }
			if (-not (Test-Path -LiteralPath "$model.json")) { return 'piper voice .onnx.json not found' }
		}
		'espeak' { if (-not (Get-EspeakPath)) { return 'eSpeak NG not found' } }
		'sapi' {
			try { Add-Type -AssemblyName System.Speech } catch { return 'no Windows speech' }
		}
		default {
			if (-not (Get-ApiKey $name)) { return "no $name key in garrys_job_keys.cfg" }
			if (-not $cfg.$name.model) { return "no $name.model in bridge_config.json" }
		}
	}
	return ''
}

function Get-Voice([string]$name, [int]$number) {
	$list = @(if ($name -eq 'piper') { $cfg.piper.speakers } else { $cfg.$name.voices })
	if ($list.Count -eq 0) { throw "no voices for $name in the config" }
	return $list[(($number - 1) % $list.Count + $list.Count) % $list.Count]
}

function Start-Tool([string]$exe, [string]$arguments, [bool]$pipes) {
	$info = New-Object Diagnostics.ProcessStartInfo
	$info.FileName = $exe
	$info.Arguments = $arguments
	$info.WorkingDirectory = Split-Path $exe -Parent
	$info.UseShellExecute = $false
	if ($pipes) {
		$info.RedirectStandardInput = $true
		$info.RedirectStandardOutput = $true
		$info.StandardOutputEncoding = [Text.Encoding]::UTF8
	}
	return [Diagnostics.Process]::Start($info)
}

function Stop-Engine([string]$name) {
	$engine = $engines[$name]
	if ($engine.process) {
		try { $engine.process.StandardInput.Close() } catch {}
		try { if (-not $engine.process.WaitForExit(1000)) { $engine.process.Kill() } } catch {}
		$engine.process.Dispose()
		$engine.process = $null
	}
	$engine.ready = $false
}

function Send-Line($process, $value) {
	$bytes = [Text.Encoding]::UTF8.GetBytes(($value | ConvertTo-Json -Compress) + "`n")
	$process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
	$process.StandardInput.BaseStream.Flush()
}

# speech that blocks (Windows voices, web requests) runs in its own runspace and
# returns '' or what went wrong
$sapiWorker = {
	param($voice, $textFile, $outFile)
	try {
		$ErrorActionPreference = 'Stop'
		Add-Type -AssemblyName System.Speech
		$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
		try {
			if ($voice.name) { $synth.SelectVoice([string]$voice.name) }
			$synth.Rate = [int]$voice.rate
			$format = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050,
				[System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
			$synth.SetOutputToWaveFile($outFile, $format)
			$synth.Speak([IO.File]::ReadAllText($textFile, [Text.Encoding]::UTF8))
		}
		finally { $synth.Dispose() }
		return ''
	}
	catch { return [string]$_.Exception.Message }
}

$cloudWorker = {
	param($url, $model, $voice, $textFile, $outFile, $key)
	try {
		$ErrorActionPreference = 'Stop'
		[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
		$ProgressPreference = 'SilentlyContinue'
		$body = @{ model = $model; voice = $voice; response_format = 'wav'
			input = [IO.File]::ReadAllText($textFile, [Text.Encoding]::UTF8) } | ConvertTo-Json -Compress
		Invoke-WebRequest -Uri $url -Method Post -UseBasicParsing -TimeoutSec 60 -OutFile $outFile `
			-Headers @{ Authorization = "Bearer $key" } -ContentType 'application/json; charset=utf-8' `
			-Body ([Text.Encoding]::UTF8.GetBytes($body))
		return ''
	}
	catch { return [string]$_.Exception.Message }
}

function Set-Deadline($run, [int]$seconds) { $run.deadline = (Get-Date).AddSeconds($seconds) }

# gives the job to a loaded persistent engine
function Send-Job($run) {
	$job = $jobs[$run.id]
	$engine = $engines[$run.engine]
	$text = [IO.File]::ReadAllText($job.textFile, [Text.Encoding]::UTF8)
	if ($run.engine -eq 'kitten') {
		Send-Line $engine.process @{ id = $run.id; text = $text; voice = [string](Get-Voice 'kitten' $job.number)
			speed = [double]$cfg.kitten.speed; out = $job.file }
		Set-Deadline $run 120
	}
	else {
		Send-Line $engine.process @{ text = $text; speaker_id = [int](Get-Voice 'piper' $job.number); output_file = $job.file }
		Set-Deadline $run 90
	}
	$run.state = 'answer'
	$run.read = $engine.process.StandardOutput.ReadLineAsync()
}

function Start-Attempt([string]$id, [string]$name) {
	$job = $jobs[$id]
	$engine = $engines[$name]
	$job.engine = $name
	$job.loading = $false
	$run = @{ id = $id; engine = $name; state = ''; read = $null; process = $null; shell = $null; handle = $null; deadline = Get-Date }
	$script:active = $run
	Remove-Item -LiteralPath $job.file -Force -ErrorAction SilentlyContinue

	if ($name -eq 'kitten' -or $name -eq 'piper') {
		if ($engine.process -and $engine.process.HasExited) {
			$engine.failures++
			Stop-Engine $name
			Write-Host "$name stopped; starting it again ($($engine.failures) of $maxRestarts)"
			if ($engine.failures -ge $maxRestarts) { throw "$name died too often" }
		}
		if (-not $engine.process) {
			if ($name -eq 'kitten') {
				$worker = Join-Path $PSScriptRoot 'kitten_worker.py'
				$engine.process = Start-Tool (Expand-ConfigPath $cfg.kitten.python) ('-u "{0}" "{1}"' -f $worker, $cfg.kitten.model) $true
				Write-Host "kitten: loading $($cfg.kitten.model)..."
				$job.loading = $true
				$run.state = 'loading'
				$run.read = $engine.process.StandardOutput.ReadLineAsync()
				Set-Deadline $run 300
				return
			}
			$engine.process = Start-Tool (Expand-ConfigPath $cfg.piper.path) ('--model "{0}" --json-input' -f (Expand-ConfigPath $cfg.piper.model)) $true
			$engine.ready = $true
		}
		Send-Job $run
	}
	elseif ($name -eq 'espeak') {
		$voice = Get-Voice 'espeak' $job.number
		if ([string]$voice.voice -notmatch '^[A-Za-z0-9+_-]+$') { throw 'bad espeak voice name in the config' }
		$arguments = '-v {0} -p {1} -s {2} -b 1 -f "{3}" -w "{4}"' -f $voice.voice, [int]$voice.pitch, [int]$voice.speed, $job.textFile, $job.file
		$run.process = Start-Tool (Get-EspeakPath) $arguments $false
		$run.state = 'exit'
		Set-Deadline $run 30
	}
	else {
		$voice = Get-Voice $name $job.number
		$shell = [PowerShell]::Create()
		if ($name -eq 'sapi') {
			[void]$shell.AddScript($sapiWorker.ToString()).AddArgument($voice).AddArgument($job.textFile).AddArgument($job.file)
		}
		else {
			[void]$shell.AddScript($cloudWorker.ToString()).AddArgument([string]$cfg.$name.url).AddArgument([string]$cfg.$name.model).
				AddArgument([string]$voice).AddArgument($job.textFile).AddArgument($job.file).AddArgument((Get-ApiKey $name))
		}
		$run.shell = $shell
		$run.handle = $shell.BeginInvoke()
		$run.state = 'shell'
		Set-Deadline $run 70
	}
}

# the next engine of the chain that has not been tried for this job
function Start-Next([string]$id) {
	$job = $jobs[$id]
	$script:active = $null
	foreach ($name in $chain) {
		if ($job.tried -contains $name) { continue }
		$job.tried += $name
		$problem = Get-Problem $name
		if ($problem) { $job.reasons += "$name`: $problem"; continue }
		try {
			Start-Attempt $id $name
			return
		}
		catch {
			$job.reasons += "$name`: $($_.Exception.Message)"
			$engines[$name].failures++
			if ($engines[$name].failures -ge $maxRestarts) { $engines[$name].disabled = "given up: $($_.Exception.Message)" }
			Stop-Engine $name
			$script:active = $null
		}
	}
	$job.status = 'failed'
	$job.engine = ''
	$job.error = 'no voice engine worked (' + ($job.reasons -join '; ') + ')'
	Set-Note $job.error
	Remove-Item -LiteralPath $job.textFile -Force -ErrorAction SilentlyContinue
}

function Set-Note([string]$value) {
	if ($script:note -ne $value) { Write-Host "voice: $value" }
	$script:note = $value
}

# $fatal: do not try this engine again in this run
function Stop-Attempt([string]$why, [bool]$kill, [bool]$fatal) {
	$run = $script:active
	$engine = $engines[$run.engine]
	Write-Host "$($run.engine) failed: $why"
	$engine.failures++
	if ($kill) {
		Stop-Engine $run.engine
		if ($run.process) { try { $run.process.Kill() } catch {} }
		if ($run.shell) { try { [void]$run.shell.BeginStop($null, $null) } catch {} }
	}
	if ($fatal -or $engine.failures -ge $maxRestarts) { $engine.disabled = "given up: $why" }
	$jobs[$run.id].reasons += "$($run.engine): $why"
	Start-Next $run.id
}

# streamed WAVs leave the lengths empty: fill them in. '' or what is wrong
function Repair-Wav([string]$file) {
	if (-not (Test-Path -LiteralPath $file)) { return 'no audio was made' }
	$bytes = [IO.File]::ReadAllBytes($file)
	if ($bytes.Length -le 44 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 4) -ne 'RIFF') { return 'the result is not a WAV file' }
	[BitConverter]::GetBytes([uint32]($bytes.Length - 8)).CopyTo($bytes, 4)
	$pos = 12
	while ($pos + 8 -le $bytes.Length) {
		$id = [Text.Encoding]::ASCII.GetString($bytes, $pos, 4)
		$size = [long][BitConverter]::ToUInt32($bytes, $pos + 4)
		$left = $bytes.Length - $pos - 8
		if ($id -eq 'data') {
			if ($size -eq 0 -or $size -gt $left) { [BitConverter]::GetBytes([uint32]$left).CopyTo($bytes, $pos + 4) }
			break
		}
		$pos += 8 + $size + ($size % 2)
	}
	[IO.File]::WriteAllBytes($file, $bytes)
	return ''
}

function Complete-Attempt {
	$run = $script:active
	$job = $jobs[$run.id]
	$problem = Repair-Wav $job.file
	if ($problem) { Stop-Attempt $problem $false $false; return }
	$engines[$run.engine].failures = 0
	$job.status = 'done'
	if ($run.engine -eq $backend) { Set-Note "using $($run.engine)" }
	else { Set-Note ("using $($run.engine) instead of $backend (" + ($job.reasons -join '; ') + ')') }
	Remove-Item -LiteralPath $job.textFile -Force -ErrorAction SilentlyContinue
	$script:active = $null
}

function Step-Active {
	$run = $script:active
	$late = (Get-Date) -gt $run.deadline
	if ($run.state -eq 'loading' -or $run.state -eq 'answer') {
		if (-not $run.read.IsCompleted) {
			if ($late) { Stop-Attempt 'it took too long' $true ($run.state -eq 'loading') }
			return
		}
		$line = $run.read.Result
		# it ended: a model that cannot load is not tried again
		if ($null -eq $line) { Stop-Attempt 'the program ended' $true ($run.state -eq 'loading'); return }
		if ($run.engine -eq 'piper') {
			# piper prints the path of each file it wrote
			Complete-Attempt
			return
		}
		$answer = $null
		try { $answer = $line.TrimStart([char]0xFEFF) | ConvertFrom-Json } catch {}
		if ($run.state -eq 'loading') {
			if ($answer -and $answer.ready) {
				$engines.kitten.ready = $true
				$jobs[$run.id].loading = $false
				try { Send-Job $run } catch { Stop-Attempt $_.Exception.Message $true $false }
				return
			}
			if ($answer -and $answer.error) { Stop-Attempt ([string]$answer.error) $true $true; return }
		}
		elseif ($answer -and $answer.id -eq $run.id) {
			if ($answer.ok) { Complete-Attempt } else { Stop-Attempt ([string]$answer.error) $false $false }
			return
		}
		# some other line: keep reading
		$run.read = $engines[$run.engine].process.StandardOutput.ReadLineAsync()
	}
	elseif ($run.state -eq 'exit') {
		if (-not $run.process.HasExited) {
			if ($late) { Stop-Attempt 'it took too long' $true $false }
			return
		}
		if ($run.process.ExitCode -eq 0) { Complete-Attempt }
		else { Stop-Attempt "it ended with code $($run.process.ExitCode)" $false $false }
	}
	elseif ($run.state -eq 'shell') {
		if (-not $run.handle.IsCompleted) {
			if ($late) { Stop-Attempt 'it took too long' $true $false }
			return
		}
		try { $problem = [string]($run.shell.EndInvoke($run.handle) | Select-Object -Last 1) }
		catch { $problem = [string]$_.Exception.Message }
		$run.shell.Dispose()
		if ($problem) { Stop-Attempt $problem $false $false } else { Complete-Attempt }
	}
}

function Update-Jobs {
	if ($script:active) {
		try { Step-Active }
		catch {
			Write-Host "speech: $($_.Exception.Message)"
			if ($script:active) { Stop-Attempt $_.Exception.Message $true $false }
		}
	}
	elseif ($queue.Count -gt 0) { Start-Next ([string]$queue.Dequeue()) }

	$old = (Get-Date).AddMinutes(-[double]$cfg.keep_minutes)
	foreach ($id in @($jobs.Keys)) {
		$job = $jobs[$id]
		if ($job.status -ne 'pending' -and $job.made -lt $old) {
			Remove-Item -LiteralPath $job.file, $job.textFile -Force -ErrorAction SilentlyContinue
			$jobs.Remove($id)
		}
	}
}

function New-Speech([int]$number, [string]$text) {
	$id = [Guid]::NewGuid().ToString('N')
	$textFile = Join-Path $temp "gj_$id.txt"
	[IO.File]::WriteAllText($textFile, ($text -replace '[\x00-\x1f]+', ' '), (New-Object Text.UTF8Encoding($false)))
	$jobs[$id] = @{ status = 'pending'; error = ''; engine = ''; loading = $false; number = $number; textFile = $textFile
		file = (Join-Path $temp "gj_$id.wav"); tried = @(); reasons = @(); made = Get-Date }
	$queue.Enqueue($id)
	return $id
}

function Send-Bytes($response, [int]$code, [byte[]]$bytes, [string]$type) {
	$response.StatusCode = $code
	$response.ContentType = $type
	$response.ContentLength64 = $bytes.Length
	$response.OutputStream.Write($bytes, 0, $bytes.Length)
	$response.Close()
}

function Send-Json($response, [int]$code, $value) {
	$json = $value | ConvertTo-Json -Compress
	Send-Bytes $response $code ([Text.Encoding]::UTF8.GetBytes($json)) 'application/json; charset=utf-8'
}

# the body as bytes, or $null when it is over the limit
function Read-Body($request, [int]$limit) {
	if ($request.ContentLength64 -gt $limit) { return $null }
	$memory = New-Object IO.MemoryStream
	$buffer = New-Object byte[] 8192
	while (($n = $request.InputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
		$memory.Write($buffer, 0, $n)
		if ($memory.Length -gt $limit) { return $null }
	}
	return ,$memory.ToArray()
}

function Invoke-Request($context) {
	$request = $context.Request
	$response = $context.Response
	$hostName = $request.Headers['Host']
	if (-not [Net.IPAddress]::IsLoopback($request.RemoteEndPoint.Address) -or
		($hostName -ne "localhost:$port" -and $hostName -ne "127.0.0.1:$port") -or $request.Headers['Origin']) {
		Send-Json $response 403 @{ error = 'refused' }
		return
	}
	$method = $request.HttpMethod
	$path = $request.Url.AbsolutePath

	if ($method -eq 'GET' -and $path -cmatch '^/a/([0-9a-f]{32})\.wav$') {
		$job = $jobs[$Matches[1]]
		if ($job -and $job.status -eq 'done' -and (Test-Path -LiteralPath $job.file)) {
			Send-Bytes $response 200 ([IO.File]::ReadAllBytes($job.file)) 'audio/wav'
		}
		else { Send-Json $response 404 @{ error = 'no such audio' } }
		return
	}

	if ($request.Headers['X-GJ-Bridge'] -ne '1') {
		Send-Json $response 403 @{ error = 'refused' }
		return
	}

	if ($method -eq 'GET' -and $path -eq '/ping') {
		Send-Json $response 200 @{ ok = $true; backend = $backend; note = $script:note }
	}
	elseif ($method -eq 'POST' -and $path -eq '/speech') {
		$body = Read-Body $request $MaxSpeech
		if ($null -eq $body) { Send-Json $response 413 @{ error = 'too long' }; return }
		$data = [Text.Encoding]::UTF8.GetString($body) | ConvertFrom-Json
		$text = [string]$data.text
		if (-not $text.Trim() -or $text.Length -gt 1500) { Send-Json $response 400 @{ error = 'bad text' }; return }
		if ($jobs.Count -ge 200 -or $queue.Count -ge 8) { Send-Json $response 429 @{ error = 'too many jobs' }; return }
		$id = New-Speech ([int]$data.voice) $text
		Send-Json $response 200 @{ id = $id; status = 'pending' }
	}
	elseif ($method -eq 'GET' -and $path -cmatch '^/speech/([0-9a-f]{32})$') {
		$job = $jobs[$Matches[1]]
		if ($job) {
			Send-Json $response 200 @{ status = $job.status; error = $job.error; engine = $job.engine
				note = $script:note; loading = [bool]$job.loading }
		}
		else { Send-Json $response 404 @{ error = 'no such job' } }
	}
	elseif ($path -cmatch '^/doc/([a-z0-9_]{1,32})$') {
		$name = $Matches[1]
		if ($method -eq 'PUT') {
			$body = Read-Body $request $MaxDoc
			if ($null -eq $body) { Send-Json $response 413 @{ error = 'too large' }; return }
			if (-not $docs.ContainsKey($name) -and $docs.Count -ge 32) { Send-Json $response 429 @{ error = 'too many documents' }; return }
			$docs[$name] = $body
			Send-Json $response 200 @{ ok = $true }
		}
		elseif ($method -eq 'GET') {
			if ($docs.ContainsKey($name)) { Send-Bytes $response 200 $docs[$name] 'text/plain; charset=utf-8' }
			else { Send-Json $response 404 @{ error = 'no such document' } }
		}
		elseif ($method -eq 'DELETE') {
			$docs.Remove($name)
			Send-Json $response 200 @{ ok = $true }
		}
		else { Send-Json $response 405 @{ error = 'method' } }
	}
	else { Send-Json $response 404 @{ error = 'not found' } }
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://localhost:$port/")
$listener.Start()
Write-Host "Garry's Job bridge on http://localhost:$port/. Ctrl+C stops it."
foreach ($name in $chain) {
	$problem = Get-Problem $name
	if ($problem) { Write-Host "  $name`: not usable, $problem" } else { Write-Host "  $name`: found" }
}

try {
	while ($listener.IsListening) {
		$pending = $listener.BeginGetContext($null, $null)
		while (-not $pending.AsyncWaitHandle.WaitOne(50)) { Update-Jobs }
		$context = $listener.EndGetContext($pending)
		try {
			Update-Jobs
			Invoke-Request $context
		}
		catch {
			Write-Host "request failed: $($_.Exception.Message)"
			try { Send-Json $context.Response 500 @{ error = 'bridge error' } } catch {}
		}
	}
}
finally {
	$listener.Close()
	Stop-Engine 'kitten'
	Stop-Engine 'piper'
	foreach ($job in $jobs.Values) {
		Remove-Item -LiteralPath $job.textFile, $job.file -Force -ErrorAction SilentlyContinue
	}
}
