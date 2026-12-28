<# : Kindle Windows 10 - arquivo unico (CMD + PowerShell)
@echo off
setlocal DisableDelayedExpansion
title Kindle Windows 10
set "KINDLE_WINDOWS10_SELF=%~f0"
set "KINDLE_WINDOWS10_ACAO=%~1"
set "KINDLE_WINDOWS10_SID="
set "KINDLE_WINDOWS10_PAUSA="
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "& ([ScriptBlock]::Create([IO.File]::ReadAllText($env:KINDLE_WINDOWS10_SELF)))"
exit /b %errorlevel%
#>
# =====================================================================
#  Kindle Windows 10  -  instala e desinstala o Kindle da Microsoft Store
#
#  Instalar:
#   1. Baixa a ultima versao ORIGINAL do Kindle direto da Microsoft para a
#      pasta "packages", ao lado deste script, e confere hash e assinatura.
#   2. Ainda em "packages", descompacta o app e muda UM atributo do manifesto:
#      a versao minima do Windows. Nenhum programa da Amazon sofre alteracao.
#   3. Se ja houver um Kindle instalado, pede permissao e o desinstala.
#   4. Copia o app para C:\Program Files\AMZNKindle.AmazonKindleReadingApp e
#      o registra com o comando nativo Add-AppxPackage -Register.
#
#  O que VOCE faz: liga o Modo de Desenvolvedor do Windows antes de instalar
#  e o mantem ligado enquanto usar o Kindle. O script so confere e avisa.
#
#  Uso: dois cliques (menu) ou  kindle_windows10.cmd instalar|desinstalar
# =====================================================================

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$ProdutoId    = '9P8JQ0JJSTLL'
$AppNome      = 'AMZNKindle.AmazonKindleReadingApp'
$AppEditor    = 'CN=0FFC96E0-F797-4E94-87FB-CA2F8265EC08'   # editor da Amazon na Store
$MinWin       = '10.0.19041.0'                              # base do Windows 10 2004 a 22H2
$PastaApp     = Join-Path $env:ProgramFiles $AppNome        # nome oficial do pacote, sem a versao: so existe uma instalacao por vez
$PastaPacotes = Join-Path ([IO.Path]::GetDirectoryName($env:KINDLE_WINDOWS10_SELF)) 'packages'
$Tmp          = Join-Path $PastaPacotes '_temp'
$UrlFe3       = 'https://fe3cr.delivery.mp.microsoft.com/ClientWebService/client.asmx'
$UrlsCatalogo = @(
    "https://storeedgefd.dsx.mp.microsoft.com/v9.0/products/${ProdutoId}?market=US&locale=en-us&deviceFamily=Windows.Desktop",
    "https://displaycatalog.mp.microsoft.com/v7.0/products/${ProdutoId}?fieldsTemplate=Details&market=US&languages=en-US"
)

# ---------- Mensagens ----------
function Write-Passo([string]$t) { Write-Host ''; Write-Host "==> $t" -ForegroundColor Cyan }
function Write-Ok([string]$t)    { Write-Host "    [OK] $t" -ForegroundColor Green }
function Write-Info([string]$t)  { Write-Host "    $t" }
function Write-Aviso([string]$t) { Write-Host "    [!] $t" -ForegroundColor Yellow }
function Write-Falha([string]$t) { Write-Host "    [X] $t" -ForegroundColor Red }
function Confirm-SimNao([string]$Pergunta) {
    while ($true) {
        $r = (Read-Host "    $Pergunta (S/N)").Trim().ToUpperInvariant()
        if ($r -eq 'S' -or $r -eq 'SIM') { return $true }
        if ($r -match '^N(.O)?$') { return $false }   # N ou NAO, com ou sem til
    }
}

# ---------- Sistema ----------
function Get-Sid { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
function Test-Admin {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Get-Build { [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber }
function Get-LivreGB([string]$Pasta) {
    try { return [math]::Round((New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Pasta))).AvailableFreeSpace / 1GB, 1) } catch { return $null }   # pasta de rede: nao da para medir
}
function Get-Kindle { Get-AppxPackage -Name $AppNome | Select-Object -First 1 }
function Test-ModoDev {
    $p = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue
    return [bool]($p -and $p.AllowDevelopmentWithoutDevLicense -eq 1)
}
function Show-AvisoModoDev {
    Write-Host ''
    Write-Aviso 'O Modo de Desenvolvedor do Windows esta DESLIGADO.'
    Write-Info 'O Kindle precisa dele para ser instalado e pode deixar de abrir se for desligado depois.'
    Write-Info 'Como ligar:'
    Write-Info '  1. Abra Configuracoes > Atualizacao e Seguranca > Para desenvolvedores'
    Write-Info '     (atalho: tecle Win+R, digite ms-settings:developers e de Enter)'
    Write-Info '  2. Ligue a chave "Modo de Desenvolvedor" e confirme com Sim'
}
function Wait-ModoDev {
    while (-not (Test-ModoDev)) {
        Show-AvisoModoDev
        if (-not (Confirm-SimNao 'Ja ligou? [N = cancelar a instalacao]')) { return $false }
    }
    return $true
}
function Assert-Requisitos {
    $b = Get-Build
    if ($b -ge 22000) { throw 'Este PC ja tem Windows 11: instale o Kindle direto pela Microsoft Store.' }
    if ($b -lt 19041) { throw "Windows 10 antigo demais (build $b). Requer a versao 2004 ou mais nova." }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Requer Windows de 64 bits.' }
    foreach ($p in $PastaPacotes, $PastaApp) {
        $l = Get-LivreGB $p
        if ($null -ne $l -and $l -lt 4) { throw "Espaco insuficiente no disco de ${p}: $l GB livres; sao precisos 4 GB durante a instalacao." }
    }
}
function Remove-Pasta([string]$Pasta) {
    for ($t = 1; Test-Path -LiteralPath $Pasta; $t++) {
        try { Remove-Item -LiteralPath $Pasta -Recurse -Force } catch {
            if ($t -ge 3) { throw "Nao consegui apagar $Pasta. Reinicie o PC e tente de novo. ($($_.Exception.Message))" }
            Start-Sleep -Seconds 2   # o app pode ainda estar fechando
        }
    }
}

# ---------- Conversa com a Microsoft Store ----------
# Mesmo protocolo (Windows Update/FE3) que o proprio Windows usa para baixar apps.
# Modelo das mensagens: alt-app-installer-cli (MIT, Copyright (c) 2024 Jishnu M) e StoreLib (MPL 2.0).
$ListaA = '1,2,3,11,19,544,549,2359974,2359977,5169044,8788830,23110993,23110994,54341900,54343656,59830006,59830007,59830008,60484010,62450018,62450019,62450020,66027979,66053150,97657898,98822896,98959022,98959023,98959024,98959025,98959026,104433538,104900364,105489019,117765322,129905029,130040031,132387090,132393049,133399034,138537048,140377312,143747671,158941041,158941042,158941043,158941044,159123858,159130928,164836897,164847386,164848327,164852241,164852246,164852252,164852253'
$ListaB = '10,17,2359977,5143990,5169043,5169047,8806526,9125350,9154769,10809856,23110995,23110996,23110999,23111000,23111001,23111002,23111003,23111004,24513870,28880263,30077688,30486944,30526991,30528442,30530496,30530501,30530504,30530962,30535326,30536242,30539913,30545142,30545145,30545488,30546212,30547779,30548797,30548860,30549262,30551160,30551161,30551164,30553016,30553744,30554014,30559008,30559011,30560006,30560011,30561006,30563261,30565215,30578059,30664998,30677904,30681618,30682195,30685055,30702579,30708772,30709591,30711304,30715418,30720106,30720273,30732075,30866952,30866964,30870749,30877852,30878437,30890151,30892149,30990917,31049444,31190936,31196961,31197811,31198836,31202713,31203522,31205442,31205557,31207585,31208440,31208451,31209591,31210536,31211625,31212713,31213588,31218518,31219420,31220279,31220302,31222086,31227080,31229030,31238236,31254198,31258008,36436779,36437850,36464012,41916569,47249982,47283134,58577027,58578040,58578041,58628920,59107045,59125697,59142249,60466586,60478936,66450441,66467021,66479051,75202978,77436021,77449129,85159569,90199702,90212090,96911147,97110308,98528428,98665206,98837995,98842922,98842977,98846632,98866485,98874250,98879075,98904649,98918872,98945691,98959458,98984707,100220125,100238731,100662329,100795834,100862457,103124811,103348671,104369981,104372472,104385324,104465831,104465834,104467697,104473368,104482267,104505005,104523840,104550085,104558084,104659441,104659675,104664678,104668274,104671092,104673242,104674239,104679268,104686047,104698649,104751469,104752478,104755145,104761158,104762266,104786484,104853747,104873258,104983051,105063056,105116588,105178523,105318602,105362613,105364552,105368563,105369591,105370746,105373503,105373615,105376634,105377546,105378752,105379574,105381626,105382587,105425313,105495146,105862607,105939029,105995585,106017178,106129726,106768485,107825194,111906429,115121473,115578654,116630363,117835105,117850671,118638500,118662027,118872681,118873829,118879289,118889092,119501720,119551648,119569538,119640702,119667998,119674103,119697201,119706266,119744627,119773746,120072697,120144309,120214154,120357027,120392612,120399120,120553945,120783545,120797092,120881676,120889689,120999554,121168608,121268830,121341838,121729951,121803677,122165810,125408034,127293130,127566683,127762067,127861893,128571722,128647535,128698922,128701748,128771507,129037212,129079800,129175415,129317272,129319665,129365668,129378095,129424803,129590730,129603714,129625954,129692391,129714980,129721097,129886397,129968371,129972243,130009862,130033651,130040030,130040032,130040033,130091954,130100640,130131267,130131921,130144837,130171030,130172071,130197218,130212435,130291076,130402427,130405166,130676169,130698471,130713390,130785217,131396908,131455115,131682095,131689473,131701956,132142800,132525441,132765492,132801275,133399034,134522926,134524022,134528994,134532942,134536993,134538001,134547533,134549216,134549317,134550159,134550214,134550232,134551154,134551207,134551390,134553171,134553237,134554199,134554227,134555229,134555240,134556118,134557078,134560099,134560287,134562084,134562180,134563287,134565083,134566130,134568111,134624737,134666461,134672998,134684008,134916523,135100527,135219410,135222083,135306997,135463054,135779456,135812968,136097030,136131333,136146907,136157556,136320962,136450641,136466000,136745792,136761546,136840245,138160034,138181244,138210071,138210107,138232200,138237088,138277547,138287133,138306991,138324625,138341916,138372035,138372036,138375118,138378071,138380128,138380194,138534411,138618294,138931764,139536037,139536038,139536039,139536040,140367832,140406050,140421668,140422973,140423713,140436348,140483470,140615715,140802803,140896470,141189437,141192744,141382548,141461680,141624996,141627135,141659139,141872038,141993721,142006413,142045136,142095667,142227273,142250480,142518788,142544931,142546314,142555433,142653044,143191852,143258496,143299722,143331253,143432462,143632431,143695326,144219522,144590916,145410436,146720405,150810438,151258773,151315554,151400090,151429441,151439617,151453617,151466296,151511132,151636561,151823192,151827116,151850642,152016572,153111675,153114652,153123147,153267108,153389799,153395366,153718608,154171028,154315227,154559688,154978771,154979742,154985773,154989370,155044852,155065458,155578573,156403304,159085959,159776047,159816630,160733048,160733049,160733050,160733051,160733056,164824922,164824924,164824926,164824930,164831646,164831647,164831648,164831650,164835050,164835051,164835052,164835056,164835057,164835059,164836898,164836899,164836900,164845333,164845334,164845336,164845337,164845341,164845342,164845345,164845346,164845349,164845350,164845353,164845355,164845358,164845361,164845364,164847387,164847388,164847389,164847390,164848328,164848329,164848330,164849448,164849449,164849451,164849452,164849454,164849455,164849457,164849461,164850219,164850220,164850222,164850223,164850224,164850226,164850227,164850228,164850229,164850231,164850236,164850237,164850240,164850242,164850243,164852242,164852243,164852244,164852247,164852248,164852249,164852250,164852251,164852254,164852256,164852257,164852258,164852259,164852260,164852261,164852262,164853061,164853063,164853071,164853072,164853075,168118980,168118981,168118983,168118984,168180375,168180376,168180378,168180379,168270830,168270831,168270833,168270834,168270835'

$SoapCookie = @'
<Envelope xmlns="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://www.w3.org/2005/08/addressing" xmlns:u="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd"><Header><a:Action mustUnderstand="1">http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService/GetCookie</a:Action><a:To mustUnderstand="1">https://fe3cr.delivery.mp.microsoft.com/ClientWebService/client.asmx</a:To><Security mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd"><WindowsUpdateTicketsToken xmlns="http://schemas.microsoft.com/msus/2014/10/WindowsUpdateAuthorization" u:id="ClientMSA"></WindowsUpdateTicketsToken></Security></Header><Body></Body></Envelope>
'@
$SoapSync = @'
<s:Envelope xmlns:a="http://www.w3.org/2005/08/addressing" xmlns:s="http://www.w3.org/2003/05/soap-envelope"><s:Header><a:Action s:mustUnderstand="1">http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService/SyncUpdates</a:Action><a:MessageID>urn:uuid:175df68c-4b91-41ee-b70b-f2208c65438e</a:MessageID><a:To s:mustUnderstand="1">https://fe3.delivery.mp.microsoft.com/ClientWebService/client.asmx</a:To><o:Security s:mustUnderstand="1" xmlns:o="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd"><Timestamp xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd"><Created>2017-08-05T02:03:05.038Z</Created><Expires>2017-08-05T02:08:05.038Z</Expires></Timestamp><wuws:WindowsUpdateTicketsToken wsu:id="ClientMSA" xmlns:wsu="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd" xmlns:wuws="http://schemas.microsoft.com/msus/2014/10/WindowsUpdateAuthorization"><TicketType Name="MSA" Version="1.0" Policy="MBI_SSL">retail</TicketType></wuws:WindowsUpdateTicketsToken></o:Security></s:Header><s:Body><SyncUpdates xmlns="http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService"><cookie><Expiration>2045-03-11T02:02:48Z</Expiration><EncryptedData>{0}</EncryptedData></cookie><parameters><ExpressQuery>false</ExpressQuery><InstalledNonLeafUpdateIDs>{2}</InstalledNonLeafUpdateIDs><OtherCachedUpdateIDs>{3}</OtherCachedUpdateIDs><SkipSoftwareSync>false</SkipSoftwareSync><NeedTwoGroupOutOfScopeUpdates>true</NeedTwoGroupOutOfScopeUpdates><FilterAppCategoryIds><CategoryIdentifier><Id>{1}</Id></CategoryIdentifier></FilterAppCategoryIds><TreatAppCategoryIdsAsInstalled>true</TreatAppCategoryIdsAsInstalled><AlsoPerformRegularSync>false</AlsoPerformRegularSync><ComputerSpec /><ExtendedUpdateInfoParameters><XmlUpdateFragmentTypes><XmlUpdateFragmentType>Extended</XmlUpdateFragmentType></XmlUpdateFragmentTypes><Locales><string>en-US</string><string>en</string></Locales></ExtendedUpdateInfoParameters><ClientPreferredLanguages><string>en-US</string></ClientPreferredLanguages><ProductsParameters><SyncCurrentVersionOnly>false</SyncCurrentVersionOnly><DeviceAttributes>BranchReadinessLevel=CB;CurrentBranch=rs_prerelease;FlightRing=retail;FlightingBranchName=external;IsFlightingEnabled=1;InstallLanguage=en-US;OSUILocale=en-US;InstallationType=Client;DeviceFamily=Windows.Desktop;</DeviceAttributes><CallerAttributes>Interactive=1;IsSeeker=0;</CallerAttributes><Products /></ProductsParameters></parameters></SyncUpdates></s:Body></s:Envelope>
'@
$SoapUrl = @'
<Envelope xmlns="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://www.w3.org/2005/08/addressing" xmlns:u="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd"><Header><a:Action mustUnderstand="1">http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService/GetExtendedUpdateInfo2</a:Action><a:To mustUnderstand="1">https://fe3cr.delivery.mp.microsoft.com/ClientWebService/client.asmx/secured</a:To><Security mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd"><WindowsUpdateTicketsToken xmlns="http://schemas.microsoft.com/msus/2014/10/WindowsUpdateAuthorization" u:id="ClientMSA"></WindowsUpdateTicketsToken></Security></Header><Body><GetExtendedUpdateInfo2 xmlns="http://www.microsoft.com/SoftwareDistribution/Server/ClientWebService"><updateIDs><UpdateIdentity><UpdateID>{0}</UpdateID><RevisionNumber>{1}</RevisionNumber></UpdateIdentity></updateIDs><infoTypes><XmlUpdateFragmentType>FileUrl</XmlUpdateFragmentType><XmlUpdateFragmentType>FileDecryption</XmlUpdateFragmentType></infoTypes><deviceAttributes>FlightRing=retail;</deviceAttributes></GetExtendedUpdateInfo2></Body></Envelope>
'@

function Invoke-Fe3([string]$Corpo, [switch]$Seguro) {
    $url = $UrlFe3
    if ($Seguro) { $url += '/secured' }
    $wc = New-Object Net.WebClient
    try {
        $wc.Headers['Content-Type'] = 'application/soap+xml; charset=utf-8'
        $bytes = $wc.UploadData($url, 'POST', [Text.Encoding]::UTF8.GetBytes($Corpo.Trim()))
    } finally { $wc.Dispose() }
    $x = New-Object Xml.XmlDocument
    $ms = New-Object IO.MemoryStream (, $bytes)
    try { $x.Load($ms) } finally { $ms.Dispose() }
    return , $x
}

function Get-CategoriaStore {
    $erros = @()
    foreach ($u in $UrlsCatalogo) {
        $wc = New-Object Net.WebClient
        try {
            $wc.Encoding = [Text.Encoding]::UTF8
            $m = [regex]::Match($wc.DownloadString($u), 'WuCategoryId[\\":\s]+([0-9a-fA-F-]{36})')
            if ($m.Success) { return $m.Groups[1].Value }
            $erros += 'catalogo respondeu sem o identificador do pacote'
        } catch { $erros += $_.Exception.Message } finally { $wc.Dispose() }
    }
    throw "Nao consegui consultar o catalogo da Microsoft Store: $($erros -join ' | ')"
}

function Get-PacotesStore {
    # Lista o que a Store oferece para o Kindle: o app e os componentes da Microsoft de que ele precisa
    $cat    = Get-CategoriaStore
    $cookie = (Invoke-Fe3 $SoapCookie).SelectSingleNode("//*[local-name()='EncryptedData']").InnerText
    $intsA  = ($ListaA -split ',' | ForEach-Object { "<int>$_</int>" }) -join ''
    $intsB  = ($ListaB -split ',' | ForEach-Object { "<int>$_</int>" }) -join ''
    $x      = Invoke-Fe3 ($SoapSync -f $cookie, $cat, $intsA, $intsB)

    $ids = @{}
    foreach ($n in $x.SelectNodes("//*[local-name()='UpdateInfo']")) {
        $t = $n.SelectSingleNode("*[local-name()='Xml']")
        if (-not $t -or $t.InnerText -notmatch '<SecuredFragment') { continue }
        $u = [regex]::Match($t.InnerText, '<UpdateIdentity\s[^>]*>').Value
        $ids[$n.SelectSingleNode("*[local-name()='ID']").InnerText] = @(
            [regex]::Match($u, 'UpdateID="([^"]+)"').Groups[1].Value,
            [regex]::Match($u, 'RevisionNumber="([^"]+)"').Groups[1].Value
        )
    }
    $lista = @()
    foreach ($n in $x.SelectNodes("//*[local-name()='ExtendedUpdateInfo']//*[local-name()='Update']")) {
        $id = $n.SelectSingleNode("*[local-name()='ID']")
        $t  = $n.SelectSingleNode("*[local-name()='Xml']")
        if (-not $id -or -not $t -or -not $ids.ContainsKey($id.InnerText)) { continue }
        foreach ($f in [regex]::Matches($t.InnerText, '(?s)<File\s([^>]*?)(?:/>|>(.*?)</File>)')) {
            $a = @{}
            foreach ($k in [regex]::Matches($f.Groups[1].Value, '(\w+)="([^"]*)"')) { $a[$k.Groups[1].Value] = $k.Groups[2].Value }
            if ($a['FileName'] -notmatch '\.((?:msix|appx)(?:bundle)?)$') { continue }   # ignora BlockMap e pacotes cifrados
            $ext = $Matches[1].ToLowerInvariant()
            $p = "$($a['InstallerSpecificIdentifier'])" -split '_'
            if ($p.Count -lt 5) { continue }
            $sha256 = [regex]::Match($f.Groups[2].Value, '(?s)Algorithm="SHA256"[^>]*>\s*([A-Za-z0-9+/=]+)\s*<').Groups[1].Value
            $lista += New-Object PSObject -Property @{
                Nome = $p[0]; Versao = [version]$p[1]; Arq = $p[2].ToLowerInvariant(); Ext = $ext
                UpdateId = $ids[$id.InnerText][0]; Revisao = $ids[$id.InnerText][1]
                Sha1 = $a['Digest']; Sha256 = $sha256; Tamanho = [long]$a['Size']
            }
        }
    }
    return $lista
}

function Get-UrlPacote($Pacote) {
    $x = Invoke-Fe3 ($SoapUrl -f $Pacote.UpdateId, $Pacote.Revisao) -Seguro
    $cand = @()
    foreach ($n in $x.SelectNodes("//*[local-name()='FileLocation']")) {
        $u = $n.SelectSingleNode("*[local-name()='Url']"); $d = $n.SelectSingleNode("*[local-name()='FileDigest']")
        if (-not $u) { continue }
        if ($d -and $d.InnerText -eq $Pacote.Sha1) { $cand = @($u.InnerText) + $cand }
        elseif ($u.InnerText.Length -ne 99)        { $cand += $u.InnerText }   # enderecos com 99 letras sao do BlockMap
    }
    foreach ($u in $cand) { if ($u -match '^https?://[a-z0-9.-]+\.(microsoft|windowsupdate)\.com/') { return $u } }
    throw "A Microsoft nao devolveu o endereco de download de $($Pacote.Nome)."
}

# ---------- Download e verificacao ----------
function Save-Arquivo([string]$Url, [string]$Destino, [long]$Tamanho, [string]$Rotulo) {
    if (Test-Path -LiteralPath $Destino) { [IO.File]::Delete($Destino) }
    for ($tent = 1; $tent -le 5; $tent++) {
        $resp = $null; $ent = $null; $sai = $null
        try {
            [long]$ja = 0
            if (Test-Path -LiteralPath $Destino) { $ja = (Get-Item -LiteralPath $Destino).Length }
            if ($Tamanho -gt 0 -and $ja -eq $Tamanho) { return }
            $req = [Net.HttpWebRequest]::Create($Url)
            $req.Timeout = 60000; $req.ReadWriteTimeout = 60000
            if ($ja -gt 0) { $req.AddRange($ja) }
            $resp = $req.GetResponse()
            $modo = [IO.FileMode]::Append
            if ([int]$resp.StatusCode -ne 206) { $ja = 0; $modo = [IO.FileMode]::Create }
            [long]$total = $ja + $resp.ContentLength
            $ent = $resp.GetResponseStream()
            $sai = New-Object IO.FileStream ($Destino, $modo, [IO.FileAccess]::Write)
            $buf = New-Object byte[] 1048576
            $rel = [Diagnostics.Stopwatch]::StartNew()
            while (($lido = $ent.Read($buf, 0, $buf.Length)) -gt 0) {
                $sai.Write($buf, 0, $lido); $ja += $lido
                if ($rel.ElapsedMilliseconds -gt 500 -and $total -gt 0) {
                    Write-Progress -Activity "Baixando $Rotulo" -Status ('{0:N0} de {1:N0} MB' -f ($ja / 1MB), ($total / 1MB)) -PercentComplete ([math]::Min(100, 100 * $ja / $total))
                    $rel.Restart()
                }
            }
            if ($Tamanho -gt 0 -and $ja -ne $Tamanho) { throw "conexao interrompida em $ja de $Tamanho bytes" }
            Write-Progress -Activity "Baixando $Rotulo" -Completed
            return
        } catch {
            if ($tent -eq 5) { throw "Falha ao baixar ${Rotulo}: $($_.Exception.Message)" }
            Write-Aviso "Download interrompido; tentando de novo ($tent de 4)..."
            Start-Sleep -Seconds (2 * $tent)
        } finally {
            if ($sai) { $sai.Dispose() }; if ($ent) { $ent.Dispose() }; if ($resp) { $resp.Dispose() }
        }
    }
}

function Get-HashB64([string]$Arquivo, [string]$Alg) {
    $h = [Security.Cryptography.HashAlgorithm]::Create($Alg); $s = [IO.File]::OpenRead($Arquivo)
    try { return [Convert]::ToBase64String($h.ComputeHash($s)) } finally { $s.Dispose(); $h.Dispose() }
}

function Assert-Hash([string]$Arquivo, $Pacote) {
    # O hash vem da Microsoft por HTTPS; o arquivo vem do CDN. Tem de bater.
    if ($Pacote.Sha256)   { $ok = (Get-HashB64 $Arquivo 'SHA256') -eq $Pacote.Sha256 }
    elseif ($Pacote.Sha1) { $ok = (Get-HashB64 $Arquivo 'SHA1') -eq $Pacote.Sha1 }
    else { throw 'A Microsoft nao informou o hash do arquivo; por seguranca, nao vou continuar.' }
    if (-not $ok) { throw "O arquivo baixado ($($Pacote.Nome)) nao confere com o hash oficial. Nada foi instalado." }
}

function Get-PacoteStore($Pacote, [string]$Pasta) {
    # So recebe o nome definitivo depois que o hash confere
    $arq = Join-Path $Pasta "$($Pacote.Nome)_$($Pacote.Versao)_$($Pacote.Arq).$($Pacote.Ext)"
    try {
        Save-Arquivo (Get-UrlPacote $Pacote) "$arq.parcial" $Pacote.Tamanho $Pacote.Nome
        Assert-Hash "$arq.parcial" $Pacote
        [IO.File]::Delete($arq); [IO.File]::Move("$arq.parcial", $arq)
    } finally { [IO.File]::Delete("$arq.parcial") }
    return $arq
}

function Assert-KindleOficial([string]$Arquivo) {
    # O hash ja foi conferido; aqui confirma que o conteudo e a assinatura sao da Amazon
    $a = Get-AuthenticodeSignature -LiteralPath $Arquivo
    $quem = ''; if ($a.SignerCertificate) { $quem = $a.SignerCertificate.Subject }
    $i = Get-IdentidadePacote $Arquivo
    if (-not $i -or $i.Nome -ne $AppNome -or $i.Editor -ne $AppEditor -or $quem -ne $AppEditor) { throw 'O arquivo baixado nao corresponde ao Kindle oficial da Amazon.' }
    # "UnknownError/NotTrusted": o Windows nao validou a cadeia do certificado, mas o hash oficial confere
    if ("$($a.Status)" -notin 'Valid', 'UnknownError', 'NotTrusted') { throw "O pacote tem uma assinatura digital invalida ($($a.Status))." }
    return $i
}

# ---------- Pacote: leitura, extracao e modificacao (MSIX usa o formato ZIP) ----------
function Get-XmlZip([string]$Arquivo, [string]$Entrada) {
    $z = [IO.Compression.ZipFile]::OpenRead($Arquivo)
    try {
        $e = $z.GetEntry($Entrada)
        if (-not $e) { return $null }
        $x = New-Object Xml.XmlDocument; $s = $e.Open()
        try { $x.Load($s) } finally { $s.Dispose() }
        return , $x
    } finally { $z.Dispose() }
}

function Get-IdentidadePacote([string]$Arquivo) {
    $x = Get-XmlZip $Arquivo 'AppxMetadata/AppxBundleManifest.xml'; $bundle = [bool]$x
    if (-not $x) { $x = Get-XmlZip $Arquivo 'AppxManifest.xml' }
    if (-not $x) { return $null }
    $i = $x.SelectSingleNode("/*/*[local-name()='Identity']")
    New-Object PSObject -Property @{ Nome = $i.GetAttribute('Name'); Editor = $i.GetAttribute('Publisher'); Versao = [version]$i.GetAttribute('Version'); Bundle = $bundle; Xml = $x }
}

function Expand-AppDoBundle([string]$Bundle, $Identidade) {
    # Dentro do bundle ha um pacote por arquitetura; prefere x64
    $apps = @($Identidade.Xml.SelectNodes("//*[local-name()='Package'][@Type='application']"))
    $esc = $null
    foreach ($arq in 'x64', 'x86', 'neutral') {
        $esc = $apps | Where-Object { $_.GetAttribute('Architecture') -eq $arq } | Select-Object -First 1
        if ($esc) { break }
    }
    if (-not $esc) { throw 'O pacote nao contem versao x64 nem x86.' }
    if ($Identidade.Xml.SelectSingleNode("//*[local-name()='Package'][@Type='resource']")) { Write-Aviso 'O pacote traz idiomas separados; a interface pode aparecer so no idioma padrao.' }
    $dest = Join-Path $Tmp 'app.msix'
    $z = [IO.Compression.ZipFile]::OpenRead($Bundle)
    try {
        $e = $z.Entries | Where-Object { [Uri]::UnescapeDataString($_.FullName) -eq $esc.GetAttribute('FileName') } | Select-Object -First 1
        if (-not $e) { throw 'Pacote interno nao encontrado no bundle.' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
    } finally { $z.Dispose() }
    return $dest
}

function Expand-Pacote([string]$Arquivo, [string]$Destino) {
    $base = [IO.Path]::GetFullPath($Destino).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    [IO.Directory]::CreateDirectory($base) | Out-Null
    $z = [IO.Compression.ZipFile]::OpenRead($Arquivo)
    try {
        $n = 0; $rel = [Diagnostics.Stopwatch]::StartNew()
        foreach ($e in $z.Entries) {
            $n++
            $nome = [Uri]::UnescapeDataString($e.FullName)
            if ($nome.EndsWith('/')) { continue }
            # Assinatura e indices so valem para o pacote fechado; pasta solta nao os usa
            if ($nome -in 'AppxSignature.p7x', 'AppxBlockMap.xml', '[Content_Types].xml' -or $nome.StartsWith('AppxMetadata/')) { continue }
            $alvo = [IO.Path]::GetFullPath((Join-Path $base $nome))
            if (-not $alvo.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { throw "Caminho invalido no pacote: $nome" }
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($alvo)) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $alvo, $true)
            if ($rel.ElapsedMilliseconds -gt 500) {
                Write-Progress -Activity 'Descompactando o Kindle' -PercentComplete (100 * $n / $z.Entries.Count); $rel.Restart()
            }
        }
        Write-Progress -Activity 'Descompactando o Kindle' -Completed
    } finally { $z.Dispose() }
}

function Edit-Manifesto([string]$Arquivo) {
    # Unica alteracao feita no app: a versao minima do Windows
    $x = New-Object Xml.XmlDocument; $x.PreserveWhitespace = $true; $x.Load($Arquivo)
    foreach ($n in $x.SelectNodes("/*/*[local-name()='Dependencies']/*[local-name()='TargetDeviceFamily']")) {
        $antes = $n.GetAttribute('MinVersion')
        if ([version]$antes -gt [version]$MinWin) { $n.SetAttribute('MinVersion', $MinWin); Write-Ok "Versao minima do Windows: $antes -> $MinWin" }
    }
    $cfg = New-Object Xml.XmlWriterSettings; $cfg.Encoding = New-Object Text.UTF8Encoding $false
    $cfg.NewLineHandling = [Xml.NewLineHandling]::None   # mantem as quebras de linha do original
    $w = [Xml.XmlWriter]::Create($Arquivo, $cfg)
    try { $x.Save($w) } finally { $w.Dispose() }
    return , $x
}

# ---------- Componentes da Microsoft exigidos pelo app ----------
function Test-Dependencia([string]$Nome, [string]$Arq, [version]$Min) {
    [bool](Get-AppxPackage -Name $Nome | Where-Object { "$($_.Architecture)" -in $Arq, 'Neutral' -and [version]$_.Version -ge $Min })
}

function Install-Dependencias($Manifesto, $Catalogo) {
    $arq = $Manifesto.SelectSingleNode("/*/*[local-name()='Identity']").GetAttribute('ProcessorArchitecture').ToLowerInvariant()
    if ($arq -notin 'x86', 'x64') { $arq = 'x64' }
    foreach ($d in $Manifesto.SelectNodes("/*/*[local-name()='Dependencies']/*[local-name()='PackageDependency']")) {
        $nome = $d.GetAttribute('Name'); $min = [version]$d.GetAttribute('MinVersion')
        if (Test-Dependencia $nome $arq $min) { Write-Ok "$nome ja instalado"; continue }
        Write-Info "Instalando $nome ($arq)..."

        # 1a opcao: a propria Store
        $p = $Catalogo | Where-Object { $_.Nome -eq $nome -and $_.Arq -in $arq, 'neutral' -and $_.Versao -ge $min } | Sort-Object Versao -Descending | Select-Object -First 1
        if ($p) { try { Add-AppxPackage -Path (Get-PacoteStore $p $Tmp) } catch { Write-Aviso "Pela Store nao deu ($($_.Exception.Message)); tentando o link direto da Microsoft." } }

        # 2a opcao: links publicos da Microsoft
        if (-not (Test-Dependencia $nome $arq $min)) {
            if ($nome -eq 'Microsoft.VCLibs.140.00.UWPDesktop') {
                $f = Join-Path $Tmp 'vclibs.appx'
                Save-Arquivo "https://aka.ms/Microsoft.VCLibs.$arq.14.00.Desktop.appx" $f 0 $nome
                Add-AppxPackage -Path $f     # o Windows confere a assinatura da Microsoft ao instalar
            } elseif ($nome -match '^Microsoft\.WindowsAppRuntime\.(\d+\.\d+)$') {
                $f = Join-Path $Tmp 'windowsappruntime.exe'
                Save-Arquivo "https://aka.ms/windowsappsdk/$($Matches[1])/latest/windowsappruntimeinstall-$arq.exe" $f 0 $nome
                $a = Get-AuthenticodeSignature -LiteralPath $f
                if ("$($a.Status)" -ne 'Valid' -or $a.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw 'O instalador do Windows App Runtime nao tem assinatura valida da Microsoft.' }
                Start-Process -FilePath $f -ArgumentList '--quiet' -Wait
            }
        }
        if (-not (Test-Dependencia $nome $arq $min)) { throw "Nao consegui instalar o componente $nome $min ou superior." }
        Write-Ok "$nome instalado"
    }
}

# ---------- Registro no Windows ----------
function Show-ErroAppx($Erro) {
    $m = "$($Erro.Exception.Message)"
    Write-Falha $m
    $dica = switch -Regex ($m) {
        '0x80073CFF' { 'O Modo de Desenvolvedor nao esta ativo ou ha uma politica bloqueando.'; break }
        '0x80073CFD' { 'O Windows ainda considera a versao do sistema incompativel.'; break }
        '0x80073CF3' { 'Falta um componente ou ha conflito com outra instalacao do Kindle.'; break }
        '0x80080204' { 'O manifesto usa um recurso que o Windows 10 nao conhece. Esta versao do app nao serve.'; break }
        default      { $null }
    }
    if ($dica) { Write-Aviso $dica }
    $id = [regex]::Match($m, '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}').Value
    if ($id) { try { Get-AppPackageLog -ActivityID $id | Select-Object -Last 8 | ForEach-Object { Write-Info $_.Message } } catch { Write-Verbose "$_" } }
}

function Move-ParaReinicio([string]$Arquivo) {
    # Um arquivo em uso nao pode ser apagado, mas pode ser movido: sai da pasta agora e o Windows o apaga ao reiniciar
    if (-not ('KindleWindows10.Arquivo' -as [type])) {
        Add-Type -Namespace KindleWindows10 -Name Arquivo -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool MoveFileEx(string de, string para, int modo);'
    }
    $novo = Join-Path $env:SystemRoot "Temp\kindle_windows10-$([guid]::NewGuid()).tmp"
    [IO.File]::Move($Arquivo, $novo)
    [void][KindleWindows10.Arquivo]::MoveFileEx($novo, [NullString]::Value, 4)   # 4 = apagar na proxima inicializacao
}

function Remove-PastaApp {
    if (-not (Test-Path -LiteralPath $PastaApp)) { return }
    Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith("$PastaApp\", [StringComparison]::OrdinalIgnoreCase) } | Stop-Process -Force -ErrorAction SilentlyContinue
    try { Remove-Item -LiteralPath $PastaApp -Recurse -Force; return } catch { Write-Verbose "$_" }
    # O Windows pode manter as fontes (.ttf) do Kindle em uso mesmo depois de o app fechar
    & icacls.exe $PastaApp /reset /T /C /Q | Out-Null
    $presos = 0
    try {
        foreach ($f in @(Get-ChildItem -LiteralPath $PastaApp -Recurse -File -Force)) {
            try { Remove-Item -LiteralPath $f.FullName -Force } catch { Move-ParaReinicio $f.FullName; $presos++ }
        }
        Remove-Item -LiteralPath $PastaApp -Recurse -Force
    } catch { throw "Nao consegui apagar $PastaApp. Reinicie o PC e tente de novo. ($($_.Exception.Message))" }
    if ($presos) { Write-Info "$presos arquivo(s) em uso pelo Windows foram retirados da pasta e serao apagados quando o PC reiniciar." }
}

function Remove-Kindle([switch]$ManterDados) {
    foreach ($k in @(Get-AppxPackage -Name $AppNome)) {
        # O Windows so sabe manter os dados de apps registrados a partir de uma pasta, como este
        if ($ManterDados -and $k.IsDevelopmentMode) { Remove-AppxPackage -Package $k.PackageFullName -PreserveApplicationData }
        else { Remove-AppxPackage -Package $k.PackageFullName }
    }
    Remove-PastaApp
}

# ---------- Acoes ----------
function Install-Kindle {
    Assert-Requisitos
    Write-Passo 'Consultando a Microsoft Store'
    $catalogo = @(Get-PacotesStore)
    $novo = $catalogo | Where-Object { $_.Nome -eq $AppNome } | Sort-Object Versao -Descending | Select-Object -First 1
    if (-not $novo) { throw 'A Store respondeu, mas sem o pacote do Kindle.' }
    $atual = Get-Kindle
    Write-Info "Versao instalada ....... $(if ($atual) { $atual.Version } else { 'nenhuma' })"
    Write-Info "Versao a ser instalada . $($novo.Versao)"
    if ($atual) {
        Write-Host ''
        Write-Aviso "Para continuar, a versao $($atual.Version) sera desinstalada antes de instalar a $($novo.Versao)."
        if ($atual.IsDevelopmentMode) { Write-Info 'O login e os livros baixados neste PC serao mantidos.' }
        else { Write-Info 'O login e os livros baixados neste PC serao apagados. Sua biblioteca continua na Amazon.' }
        if (-not (Confirm-SimNao 'Permite a desinstalacao?')) { Write-Info 'Instalacao abortada. Nada foi alterado.'; return }
    }

    $etapa = 'preparo'
    try {
        Write-Passo "Baixando o Kindle $($novo.Versao) ($([math]::Round($novo.Tamanho / 1MB)) MB)"
        Remove-Pasta $Tmp
        [IO.Directory]::CreateDirectory($Tmp) | Out-Null
        $pacote = Get-PacoteStore $novo $PastaPacotes
        $ident = Assert-KindleOficial $pacote
        Write-Ok "Pacote original conferido: $pacote"

        Write-Passo 'Modificando o pacote'
        $msix = $pacote; if ($ident.Bundle) { $msix = Expand-AppDoBundle $pacote $ident }
        $pronto = Join-Path $Tmp 'app'
        Expand-Pacote $msix $pronto
        $man = Edit-Manifesto (Join-Path $pronto 'AppxManifest.xml')

        Write-Passo 'Componentes da Microsoft'
        Install-Dependencias $man $catalogo

        $etapa = 'remocao'
        if ($atual) { Write-Passo "Desinstalando o Kindle $($atual.Version)" }
        Remove-Kindle -ManterDados
        if ($atual) { Write-Ok 'Versao anterior desinstalada' }

        Write-Passo "Instalando o Kindle $($novo.Versao)"
        $etapa = 'copia'
        Copy-Item -LiteralPath $pronto -Destination $PastaApp -Recurse
        try { Add-AppxPackage -Register (Join-Path $PastaApp 'AppxManifest.xml') -ForceApplicationShutdown } catch { Show-ErroAppx $_; throw 'O Windows recusou a instalacao do app.' }
        if (-not (Get-Kindle)) { throw 'O Windows nao registrou o app.' }
        Write-Ok "Kindle $((Get-Kindle).Version) instalado em $PastaApp"
        Write-Info 'Abra-o pelo menu Iniciar. Mantenha o Modo de Desenvolvedor ligado enquanto usa-lo.'
        Write-Info "O pacote baixado ficou em $PastaPacotes. Apague-o se nao quiser guarda-lo."
    } catch {
        $erro = $_
        if ($etapa -eq 'copia') { try { Remove-Kindle } catch { Write-Aviso $_.Exception.Message } }
        $k = Get-Kindle
        if ($k) { Write-Aviso "O Kindle $($k.Version) continua instalado." } else { Write-Aviso 'O Kindle nao ficou instalado.' }
        throw $erro
    } finally {
        try { Remove-Pasta $Tmp } catch { Write-Aviso $_.Exception.Message }
    }
}

function Uninstall-Kindle {
    Write-Passo 'Desinstalar'
    $atual = Get-Kindle
    if (-not $atual) {
        Remove-PastaApp   # sobras, se o app foi removido pelas Configuracoes do Windows
        Write-Info 'O Kindle nao esta instalado.'
        return
    }
    Write-Info "Versao instalada: $($atual.Version)"
    Write-Info 'O login e os livros baixados neste PC serao apagados. Sua biblioteca continua na Amazon.'
    if (-not (Confirm-SimNao 'Desinstalar?')) { Write-Info 'Nada foi alterado.'; return }
    Remove-Kindle
    Write-Ok 'Kindle desinstalado'
    if (Test-ModoDev) { Write-Aviso 'O Modo de Desenvolvedor continua ligado. Se nao o usa para mais nada, desligue em Configuracoes > Atualizacao e Seguranca > Para desenvolvedores.' }
}

function Invoke-Acao([string]$Acao) {
    if ($Acao -eq 'instalar' -and -not (Wait-ModoDev)) { Write-Info 'Instalacao cancelada. Nada foi alterado.'; return 1 }
    if (-not (Test-Admin)) {
        # Reabre so esta acao com permissao de administrador (janela do UAC)
        $cmd = '$env:KINDLE_WINDOWS10_SELF=''{0}'';$env:KINDLE_WINDOWS10_ACAO=''{1}'';$env:KINDLE_WINDOWS10_SID=''{2}'';$env:KINDLE_WINDOWS10_PAUSA=''1'';& ([ScriptBlock]::Create([IO.File]::ReadAllText($env:KINDLE_WINDOWS10_SELF)))' -f ($env:KINDLE_WINDOWS10_SELF -replace "'", "''"), $Acao, (Get-Sid)
        Write-Info 'Autorize a janela do Windows (UAC) e siga na janela nova.'
        try { $p = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', "`"$cmd`"" }
        catch { Write-Falha 'Permissao de administrador negada. Nada foi alterado.'; return 1 }
        if ($p.ExitCode) { return 1 }
        return 0
    }
    $cod = 0
    try {
        if ($env:KINDLE_WINDOWS10_SID -and $env:KINDLE_WINDOWS10_SID -ne (Get-Sid)) { throw 'A senha de administrador usada pertence a outra conta. Entre no Windows com uma conta administradora e rode o script por ela.' }
        if ($Acao -eq 'instalar') { Install-Kindle | Out-Null } else { Uninstall-Kindle | Out-Null }
    } catch { Write-Host ''; Write-Falha $_.Exception.Message; $cod = 1 }
    return $cod
}

#--INICIO--
if ($env:KINDLE_WINDOWS10_ACAO -in 'instalar', 'desinstalar') {
    $cod = Invoke-Acao $env:KINDLE_WINDOWS10_ACAO
    if ($env:KINDLE_WINDOWS10_PAUSA) { Write-Host ''; Read-Host 'Pressione Enter para fechar' | Out-Null }
    exit $cod
}
if (-not (Test-ModoDev)) { Show-AvisoModoDev }
while ($true) {
    $k = Get-Kindle
    Write-Host ''
    Write-Host '  Kindle Windows 10' -ForegroundColor Cyan
    Write-Host "  Versao instalada: $(if ($k) { $k.Version } else { 'nenhuma' })"
    Write-Host '  1  Instalar a ultima versao'
    Write-Host '  2  Desinstalar'
    Write-Host '  0  Sair'
    switch ((Read-Host '  Opcao').Trim()) {
        '1' { Invoke-Acao 'instalar' | Out-Null }
        '2' { Invoke-Acao 'desinstalar' | Out-Null }
        '0' { exit 0 }
    }
}
