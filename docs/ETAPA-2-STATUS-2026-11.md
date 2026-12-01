# DevWillTech — integração da etapa 2 (mídia)

**Data:** 30 de novembro de 2026

**Status:** mudanças de mídia do projeto atualizado mescladas seletivamente ao app iOS já integrado ao backend do monorepo; integração visual em aparelho e compilação Xcode ainda pendentes.

## Base e estratégia de merge

A fonte recebida foi `DevWillTech-projeto-atualizado-etapa2-parcial.zip`. O ZIP e `mobile-ios/` já continham quase todo o mesmo projeto Xcode. O ZIP, porém, tinha uma configuração de licença desativada (`isImplemented = false`, `baseURL = nil`) e uma implementação de `RemoteIntegration` que não continha o fluxo BASIC/PRO usado neste monorepo. Substituir os arquivos integralmente teria removido ativação, bootstrap, permissões do servidor, tokens no Keychain e a solicitação PRO do Lobby.

Por isso, foram mescladas apenas as partes de mídia necessárias em `ThreeOneOSSix/ContentView.swift`. Permaneceram como fonte de verdade a configuração e o fluxo de licença já integrados em `helpers/DevWillTechLicenseConfiguration.swift`, `helpers/RemoteIntegration.swift` e na UI do Lobby. O projeto original do ZIP não foi sobrescrito.

## Mídia implementada no app integrado

`PatchPreview` e `RemoteGIFBanner` compartilham `RemoteMediaImageCache`, baseado em ImageIO. O carregador aceita arquivos locais e URLs HTTPS, decodifica PNG/imagens estáticas e quadros de GIF, e mantém a animação no `UIImageView` existente. Banner, ícone dentro da interface e previews de patches usam o carregador compartilhado.

Os arquivos são salvos em `Application Support/DevWillTech/RemoteMedia`, com chave SHA-256 da URL. Uma cópia em memória/arquivo pode ser usada por até uma hora; após esse intervalo, a próxima chamada tenta revalidar pela rede. Se a rede falhar, a cópia existente é mantida. A atualização da tela verifica cancelamento antes de aplicar o resultado da requisição, para que uma tarefa cancelada não substitua a imagem da URL selecionada posteriormente.

A chave do cache nessa implementação é a URL. Os campos de versão do conteúdo continuam sendo recebidos pelo bootstrap, mas este carregador os atualiza por validade de uma hora e por nova chamada da área, não por push. Assim, um conteúdo alterado sob a mesma URL pode aguardar o término do TTL e a próxima carga para aparecer.

O carregador da etapa 2 decodifica todos os quadros na resolução original e não mantém os antigos limites fixos de bytes, quantidade de quadros ou pixels. Isso preserva a mudança entregue no ZIP, mas **não foi medido em iPhone**: GIFs grandes ou com muitos quadros podem consumir muita memória e tempo de CPU.

## Licenças e Lobby preservados

A integração local atual continua habilitada e aponta para `https://devwill-wzlc7f5b.manus.space`; o app mantém as chamadas `/api/mobile/licenses/activate` e `/api/mobile/bootstrap`, guarda tokens de ativação no Keychain e usa permissões recebidas do servidor. A tela de solicitação PRO para Lobby também permanece: um bloqueio por BASIC não baixa/ativa o pacote; o app pede a chave PRO e continua somente após autorização efetiva.

Essa preservação significa que a implementação do ZIP que marcava a nova API como indisponível **não** foi copiada. Ela é uma fotografia do app isolado antes da integração deste monorepo, não o estado combinado atual. O código local integrado não comprova que o domínio/API estejam operacionais: na auditoria anterior, `/` redirecionou para autenticação Manus e `/api/health` retornou HTTP 500 HTML. Não houve publicação nesta etapa.

## Verificações executadas após a mesclagem

- `bash mobile-ios/Tests/verify_devwilltech_update.sh` — passou; cobre rotas de ativação/bootstrap, permissões, Keychain, revalidação antes de downloads, mídias, restauração e fluxo PRO do Lobby.
- `bash mobile-ios/Tests/verify_devwilltech_stage2_partial.sh` — passou; cobre cache/decodificação ImageIO sem os limites antigos e confirma a preservação da integração de licenças ativa.
- `bash -n` nos dois scripts — passou.
- `bash mobile-ios/Tests/check_strings_alignment.sh` — passou; 1.445 chaves em cada um dos idiomas zh-Hans, en e vi.
- Parser Python `plistlib` em `ThreeOneOSSix/Info.plist` — passou.
- `git diff --check` — passou.

## Não validado

Este ambiente Linux não dispõe de `swift`, `swiftc` ou `xcodebuild`. Portanto, não foi possível compilar o projeto, executar testes Swift, abrir simulador, instalar em aparelho, observar a animação real ou medir consumo de memória. Também não foi realizado build assinado, upload de mídia, sincronização ponta a ponta ou publicação do site/API nesta etapa.

## Arquivos alterados nesta integração

- `ThreeOneOSSix/ContentView.swift` — mídia remota/local, cache de uma hora e previews animados.
- `Tests/verify_devwilltech_update.sh` — verificações da integração existente mantidas e assertions de mídia atualizadas.
- `Tests/verify_devwilltech_stage2_partial.sh` — novo verificador estático para o estado combinado.
- `docs/ETAPA-2-STATUS-2026-11.md` — este registro integrado, substituindo a interpretação isolada do estado do ZIP.
