# Regenerates server/internal/pb from proto/eterna.proto.
# Needs: python with grpcio-tools (pip install grpcio-tools) and protoc-gen-go
#   (go install google.golang.org/protobuf/cmd/protoc-gen-go@v1.34.2) on PATH or in %USERPROFILE%\go\bin.
param([string]$Python = "python")
$root = Split-Path -Parent $PSScriptRoot
$env:PATH = "$env:USERPROFILE\go\bin;$env:PATH"
& $Python -m grpc_tools.protoc -I "$root\proto" --go_out="$root\server\internal\pb" --go_opt=paths=source_relative "$root\proto\eterna.proto"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "generated server/internal/pb/eterna.pb.go"
