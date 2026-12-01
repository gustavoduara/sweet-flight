param(
    [Parameter(Mandatory = $true)]
    [string]$JdkHome
)

$ErrorActionPreference = 'Stop'

$jdkBin = Join-Path (Resolve-Path -LiteralPath $JdkHome).Path 'bin'
$javac = Join-Path $jdkBin 'javac.exe'
$java = Join-Path $jdkBin 'java.exe'
if (-not (Test-Path -LiteralPath $javac -PathType Leaf) -or
    -not (Test-Path -LiteralPath $java -PathType Leaf)) {
    throw 'Informe a pasta de um JDK 17 ou superior que contenha bin\javac.exe e bin\java.exe.'
}

$project = Split-Path -Parent $PSScriptRoot
$sources = (Get-ChildItem -LiteralPath (Join-Path $project 'src/main/java') -Recurse -Filter '*.java' -File).FullName
$cases = @(
    @{ Name = 'Cadastrar voo SF101'; Input = @('1', 'SF101', 'Lages', 'Sao Paulo', '15/12/2026 08:00', '1', '250,00'); Expected = @('Voo cadastrado\.') }
    @{ Name = 'Cadastrar Ana'; Input = @('2', 'P1', 'Ana'); Expected = @('Passageiro cadastrado\.') }
    @{ Name = 'Cadastrar Bruno'; Input = @('2', 'P2', 'Bruno'); Expected = @('Passageiro cadastrado\.') }
    @{ Name = 'Vender para Ana'; Input = @('3', 'SF101', 'P1'); Expected = @('Venda V001 \| Voo SF101 \| Passageiro P1 - Ana \| R\$ 250,00 \| CONFIRMADA') }
    @{ Name = 'Resumir voo lotado'; Input = @('7', 'SF101'); Expected = @('Assentos ocupados: 1', 'Assentos dispon.veis: 0', 'Total de vendas confirmadas: R\$ 250,00') }
    @{ Name = 'Recusar venda para Bruno'; Input = @('3', 'SF101', 'P2'); Expected = @('Opera..o recusada: N.o h. vagas no voo SF101\.') }
    @{ Name = 'Consultar venda por voo'; Input = @('4', 'SF101'); Expected = @('Venda V001 .* CONFIRMADA') }
    @{ Name = 'Consultar venda de Ana'; Input = @('5', 'P1'); Expected = @('Venda V001 .* CONFIRMADA') }
    @{ Name = 'Consultar vendas de Bruno'; Input = @('5', 'P2'); Expected = @('Nenhuma venda encontrada\.') }
    @{ Name = 'Cancelar venda de Ana'; Input = @('6', 'V001'); Expected = @('Venda V001 .* CANCELADA') }
    @{ Name = 'Resumir voo apos cancelamento'; Input = @('7', 'SF101'); Expected = @('Assentos ocupados: 0', 'Assentos dispon.veis: 1', 'Total de vendas confirmadas: R\$ 0,00') }
    @{ Name = 'Consultar historico por voo'; Input = @('4', 'SF101'); Expected = @('Venda V001 .* CANCELADA') }
    @{ Name = 'Recusar segundo cancelamento'; Input = @('6', 'V001'); Expected = @('Opera..o recusada: A venda V001 j. est. cancelada\.') }
    @{ Name = 'Conferir vaga e total apos a recusa'; Input = @('7', 'SF101'); Expected = @('Assentos ocupados: 0', 'Assentos dispon.veis: 1', 'Total de vendas confirmadas: R\$ 0,00') }
    @{ Name = 'Encerrar'; Input = @('0'); Expected = @('Programa encerrado\.') }
)

$tempRoot = (Resolve-Path -LiteralPath ([System.IO.Path]::GetTempPath())).Path
$buildDirectory = Join-Path $tempRoot ('sweet-flight-test-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $buildDirectory | Out-Null
try {
    & $javac -version
    if ($LASTEXITCODE -ne 0) {
        throw 'Falha ao identificar a versao do JDK.'
    }

    & $javac --release 17 -encoding UTF-8 -d $buildDirectory $sources
    if ($LASTEXITCODE -ne 0) {
        throw 'Falha ao compilar o Sweet Flight.'
    }

    $scenario = foreach ($case in $cases) { $case.Input }
    $output = $scenario | & $java -cp $buildDirectory br.edu.ifsc.sweetflight.Main
    if ($LASTEXITCODE -ne 0) {
        throw "O Sweet Flight encerrou com codigo $LASTEXITCODE."
    }

    $responses = ($output -join "`n") -split '=== SWEET FLIGHT - VENDA DE PASSAGENS ==='
    if ($responses.Count -ne ($cases.Count + 1)) {
        throw "Quantidade inesperada de menus. Saida do programa:`n$($output -join "`n")"
    }

    # Cada menu abre um bloco de resposta, o que impede que outra etapa satisfaca a verificacao.
    for ($index = 0; $index -lt $cases.Count; $index++) {
        $case = $cases[$index]
        $response = $responses[$index + 1]
        foreach ($pattern in $case.Expected) {
            if ($response -cnotmatch $pattern) {
                throw "Falha em '$($case.Name)'. Padrao esperado: $pattern`nResposta:`n$response"
            }
        }
    }

    Write-Output "PASSOU: SF101 ($($cases.Count) etapas)."
}
finally {
    $resolvedBuildDirectory = (Resolve-Path -LiteralPath $buildDirectory).Path
    if ((Split-Path -Parent $resolvedBuildDirectory) -eq $tempRoot) {
        Remove-Item -LiteralPath $resolvedBuildDirectory -Recurse -Force
    }
}
