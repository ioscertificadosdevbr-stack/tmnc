# GitHub Actions — Tropa Master V5

O workflow [`build-unsigned-ipa.yml`](.github/workflows/build-unsigned-ipa.yml) valida as configurações do projeto, analisa a sintaxe Swift, executa os testes automatizados da V5, compila o scheme `3106` em Release para iOS e empacota o app como IPA. Ele é iniciado em `push`, `pull_request` ou manualmente pela aba **Actions** do GitHub (`workflow_dispatch`).

Quando a execução termina, abra a execução do workflow na aba **Actions** e baixe o artefato `Tropa-Master-V5-build-<número>`. O artefato inclui o IPA, seu arquivo SHA-256 e, quando gerados, os diagnósticos de build do Xcode.

## Assinatura

Este workflow produz um IPA **não assinado** (`unsigned`). Isso permite validar e distribuir o artefato de build, mas normalmente não permite instalar o app diretamente em um iPhone. A instalação/distribuição em dispositivo exige assinatura Apple adequada (certificado, perfil de provisionamento e entitlements compatíveis). Nenhuma credencial de assinatura foi incluída no repositório nem é necessária para este workflow.

Para adicionar assinatura posteriormente, configure os segredos do GitHub com credenciais Apple e altere o processo de assinatura/exportação de forma explícita. Nunca salve certificados, chaves privadas ou perfis de provisionamento no repositório.

## Layout esperado

Envie o conteúdo deste repositório (a pasta que contém `ThreeOneOSSix.xcodeproj` e `.github`) para a raiz do repositório GitHub. O job usa runner macOS hospedado pelo GitHub, pois `xcodebuild` e o SDK iOS não estão disponíveis em runners Linux.
