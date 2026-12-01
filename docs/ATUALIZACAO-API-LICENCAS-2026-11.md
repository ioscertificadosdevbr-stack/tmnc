# DevWillTech iOS — integração da API de licenças

**Atualizado:** 2026-11-28. **Status:** integração de cliente implementada; build iOS e validação em dispositivo não executados neste ambiente.

## Contrato e configuração

O cliente iOS usa a API central em `https://devwill-wzlc7f5b.manus.space`, configurada em `ThreeOneOSSix/helpers/DevWillTechLicenseConfiguration.swift`:

- `POST /api/mobile/licenses/activate` envia `key`, o UUID persistente do aparelho em `deviceId` e `CFBundleShortVersionString` em `appVersion`. O cliente exige HTTP 200 com `activationToken` não vazio. Erros `{error,message}` são apresentados sem descartar tokens previamente ativos.
- `POST /api/mobile/bootstrap` envia `deviceId` e todos os tokens de ativação presentes. HTTP 200 só autoriza o cliente segundo `effectivePermissions`; falhas de rede, status inesperado e respostas malformadas fecham o acesso. `license_required` e `activation_invalid` são tratados como erros de validação.
- `effectivePermissions` é a única fonte de autorização. `licenseTier` é apenas informação derivada para exibição, nunca concede acesso. O app considera `appAccess`, `basic`, `pro`, `visualMira`, `activation40`, `basicFiles`, `lobby`, `proFiles` e `allResources` nas decisões correspondentes.

A chave digitada existe somente em memória durante a solicitação e não é persistida. O token recebido é guardado como JSON por plano no Keychain, com `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. Um token recém-ativado é mantido como pendente seguro até o bootstrap identificar seu plano; assim, uma falha transitória permite retomada sem pedir a chave outra vez. Os tokens BASIC e PRO existentes são enviados juntos em inicializações futuras, sem nova solicitação ao usuário. O UUID do dispositivo permanece estável.

## Conteúdo e serviços independentes

`content.bannerGifUrl` e `content.iconUrl` só são aplicados quando HTTPS, alimentando os slots existentes `bannerGifURL` e `storeImageURL`. `bannerGifVersion` e `iconVersion` são mantidos e usados separadamente com o URL como chave de cache persistente; se a versão de um asset não mudar, o arquivo validado é reutilizado sem novo download, e uma mudança de versão invalida somente o asset correspondente. O `RemoteGIFBanner` conserva os limites existentes (8 MiB, até 32 quadros e miniaturas de até 640 px); o ícone mostrado é apenas arte de interface, não o ícone nativo SpringBoard. A lógica do relógio não foi modificada.

A API independente do catálogo, anúncios e downloads usa `DEVWILLTECH_API_BASE_URL`, configurada para o host ativo `https://devwill-wzlc7f5b.manus.space` em Debug e Release. Permanecem intactas as rotas `/api/mobile/catalog`, `/api/mobile/announcements` e `/api/mobile/patches/{id}/file`. Não foram inventadas rotas de licenciamento adicionais. Antes de qualquer download/leitura de pacote, inclusive pacote em cache local, o cliente exige um bootstrap remoto recente e acesso autorizado. O controle de integridade SHA-256 e a política de tamanho do pacote permanecem em vigor.

O caminho local de desativação e restauração dos patches ativos continua disponível, inclusive os journals/backups existentes, sem exigir uma licença para recuperar os arquivos originais.

## UI e limitações

A interface de ativação agora informa que a chave não é armazenada, exibe as mensagens legíveis da API e apresenta o estado do token/licença sem alegar uma validação pendente por ausência de integração. O cartão de licença deriva o rótulo BASIC/PRO da resposta bootstrap; os controles de acesso seguem as permissões efetivas.

O contrato não define endpoint de desvinculação. A ação existente remove tokens localmente e informa que isso não desfaz o vínculo mantido no servidor; o usuário pode continuar sujeito aos limites de dispositivos ao ativar novamente. Não foi implementado unlink remoto.

Nenhuma alteração foi feita em `/home/ubuntu/devwill`, em servidor, nem por meio de instalação ou publicação. O ambiente é Linux e não disponibiliza `xcodebuild` nem toolchain iOS; portanto, não se declara build funcional e não foram executados testes no simulador ou em aparelho. A verificação estática `Tests/verify_devwilltech_update.sh` foi atualizada para validar presença das rotas e payloads oficiais, armazenamento seguro, uso de permissões do servidor, host independente do catálogo, autorização antes de downloads e restauração local.
