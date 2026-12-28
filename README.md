# Kindle Windows 10

Script que instala, atualiza e desinstala no Windows 10 a versão atual do Kindle para PC, que a Amazon distribui pela Microsoft Store apenas para o Windows 11.

Ele baixa o pacote original direto dos servidores da Microsoft, confere o hash e a assinatura e altera um único atributo do manifesto: a versão mínima do Windows. Nenhum programa da Amazon é modificado.

Tudo fica em um só arquivo, o [`kindle_windows10.cmd`](kindle_windows10.cmd), sem nada para instalar antes.

> Projeto independente, sem vínculo com a Amazon ou a Microsoft.

## Por que este script existe

Em 30 de junho de 2026, a Amazon encerrou o suporte ao antigo Kindle para PC. O substituto é um aplicativo novo, distribuído pela Microsoft Store, e a [ajuda da Amazon][ajuda-amazon] indica o Windows 11 como único Windows compatível.

A restrição também está no próprio pacote. Em dezembro de 2026, a [Microsoft Store][store] listava a versão 1.2.4426.0 com estes requisitos:

| Requisito | Valor |
| --- | --- |
| Sistema | Windows 11, build 22000 ou mais nova |
| Arquitetura | x64 |

A última versão do Windows 10, a 22H2, é a build 19045. Como ela fica abaixo do mínimo declarado, o Windows 10 recusa a instalação. O script reduz esse mínimo no manifesto do pacote, e o Windows 10 passa a aceitá-lo.

Isso remove o bloqueio da instalação, mas não torna o Windows 10 um sistema suportado:

- A Amazon não oferece suporte ao app nesse sistema.
- Uma versão futura do Kindle pode usar recursos que só existem no Windows 11 e deixar de instalar ou de funcionar.

Se o app não funcionar no seu PC, a alternativa indicada pela Amazon para sistemas não suportados é o [Kindle para Web][kindle-web], que roda no navegador.

### PCs sem TPM 2.0

> **Atenção:** em um PC sem TPM 2.0, ou com ele desativado, o Kindle pode ser instalado e mesmo assim não funcionar.

O TPM é um componente de segurança que guarda chaves criptográficas, em um chip próprio ou no processador. O Windows 11 exige a versão 2.0, mas muitos PCs com Windows 10 não a têm.

Não está confirmado que o Kindle dependa dele.

Para conferir o seu PC, tecle `Win+R`, digite `tpm.msc` e veja se a **Versão da Especificação** é 2.0. Se nenhum TPM for encontrado, ele pode estar apenas desativado na BIOS/UEFI: a Microsoft explica [como ativá-lo][ativar-tpm].

[ajuda-amazon]: https://www.amazon.com/gp/help/customer/display.html?nodeId=GZSM7D8A85WKPYYD
[store]: https://apps.microsoft.com/detail/9p8jq0jjstll
[kindle-web]: https://www.amazon.com/KindleforWeb
[ativar-tpm]: https://support.microsoft.com/en-us/windows/enable-tpm-2-0-on-your-pc-1fd5a332-360d-4f46-a1e7-ae6b0c90645c

## Requisitos

- Windows 10 de 64 bits, da versão 2004 (build 19041) à 22H2 (build 19045). No Windows 11 o script não instala: use a Microsoft Store.
- Processador x64 (Intel ou AMD), a única arquitetura listada na Microsoft Store.
- Modo de Desenvolvedor ligado antes de instalar e enquanto você usar o Kindle. Se for desligado, o app pode deixar de abrir.
- Uma conta do Windows com permissão de administrador. Usar a senha de administrador de outra conta não funciona.
- 4 GB livres no disco do script e no disco da pasta `Arquivos de Programas`.
- Conexão com a internet.

Para ligar o Modo de Desenvolvedor, abra **Configurações > Atualização e Segurança > Para desenvolvedores** (ou tecle `Win+R` e digite `ms-settings:developers`), ligue a chave e confirme com **Sim**. O script apenas confere se ele está ligado; não o altera.

## Como usar

1. Baixe ou clone este repositório.
2. Dê dois cliques em `kindle_windows10.cmd`.
3. Escolha uma opção do menu:

   | Opção | Ação |
   | --- | --- |
   | `1` | Instalar a última versão |
   | `2` | Desinstalar |
   | `0` | Sair |

4. Autorize a janela de permissão do Windows (UAC) e siga na janela nova.

Depois de instalado, abra o Kindle pelo menu Iniciar.

**Para atualizar**, use a opção `1` de novo. O script mostra a versão instalada e a que será instalada, e pede permissão antes de desinstalar a atual.

### Pela linha de comando

Para pular o menu, informe a ação:

```bat
kindle_windows10.cmd instalar
kindle_windows10.cmd desinstalar
```

As confirmações continuam sendo pedidas. O código de saída é `1` quando há falha, quando o UAC é negado ou quando a instalação é cancelada no aviso do Modo de Desenvolvedor; nos demais casos, é `0`.

## Login e livros baixados

Sua biblioteca continua sempre na Amazon. O que muda é o que está salvo no PC:

| Situação | Login e livros baixados |
| --- | --- |
| Atualizar um Kindle instalado por este script | Mantidos |
| Substituir um Kindle instalado pela Microsoft Store | Apagados |
| Desinstalar | Apagados |

## Como funciona

Na instalação, o script:

1. Consulta o catálogo da Microsoft Store e encontra a versão mais nova do Kindle.
2. Baixa o pacote para a pasta `packages` e confere o hash informado pela Microsoft, a identidade do pacote e a assinatura da Amazon.
3. Descompacta o app em `packages\_temp` e reduz a versão mínima do Windows no `AppxManifest.xml` para `10.0.19041.0`.
4. Instala os componentes da Microsoft que o app exige e que ainda faltam no PC, como o Windows App Runtime.
5. Desinstala o Kindle atual, se houver.
6. Copia o app para `C:\Program Files\AMZNKindle.AmazonKindleReadingApp` e o registra com `Add-AppxPackage -Register`.

O Kindle atual só é removido na etapa 5. Se algo falhar antes disso, ele continua instalado.

No fim, `packages\_temp` é apagada e o pacote original fica em `packages`. Ele não é reaproveitado, pois cada instalação baixa o seu; apague-o se não quiser guardá-lo.

## Problemas comuns

| Mensagem, código ou sintoma | O que significa |
| --- | --- |
| `0x80073CFF` | O Modo de Desenvolvedor está desligado ou há uma política do Windows bloqueando a instalação. |
| `0x80073CFD` | O Windows ainda considera a versão do sistema incompatível. |
| `0x80073CF3` | Falta um componente ou há conflito com outra instalação do Kindle. |
| `0x80080204` | O manifesto usa um recurso que o Windows 10 não conhece. Essa versão do app não serve. |
| O Kindle é instalado, mas não abre ou fecha após o login | Confira se o Modo de Desenvolvedor continua ligado. Outra causa possível, não confirmada, é a [falta do TPM 2.0](#pcs-sem-tpm-20). |
| "Nao consegui apagar..." | Há arquivos em uso. Reinicie o PC e tente de novo. |
| "A senha de administrador usada pertence a outra conta" | Entre no Windows com uma conta administradora e rode o script por ela. |

## Estrutura do repositório

```text
kindle-windows10/
├── kindle_windows10.cmd   # o script (CMD + PowerShell no mesmo arquivo)
├── packages/              # pacotes baixados; só a pasta é versionada
├── LICENSE
└── README.md
```

## Créditos

As mensagens trocadas com a Microsoft Store seguem o modelo dos projetos alt-app-installer-cli (MIT, Copyright (c) 2024 Jishnu M) e StoreLib (MPL 2.0).

## Licença

Domínio público, pela [Unlicense](LICENSE).
