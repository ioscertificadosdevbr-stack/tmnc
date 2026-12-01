# Auditoria de integração — Tropa Master iOS V5

## Decisão de integração

A V5 (`TROPA-MASTER-iOS-V5-GITHUB-ACTIONS-READY.zip`) foi mantida como fonte exclusiva do código principal. O ZIP `DevWillTech-DIAGNOSTICO-TRANSFERENCIA-LOCAL.zip` foi usado somente para identificar infraestrutura ausente. Nenhum arquivo de implementação do app antigo foi copiado por cima da V5.

## Estrutura e comparação

A V5 contém 246 arquivos e o repositório de referência, 242. A comparação por caminho relativo e SHA-256 encontrou 24 caminhos presentes nos dois projetos com conteúdo diferente, 7 arquivos exclusivos da V5 e 3 arquivos exclusivos da referência. Entre os exclusivos da V5 estão os relatórios/docs de atualização de novembro de 2026 e validações DevWillTech; entre os exclusivos da referência está o workflow `.github/workflows/build-unsigned-ipa.yml`, que estava ausente na V5. Os outros arquivos exclusivos da referência são artefatos antigos de `dist/` e não foram importados.

Os 24 caminhos com conteúdo divergente incluem `ThreeOneOSSix.xcodeproj/project.pbxproj`, `ThreeOneOSSix/ContentView.swift`, `ThreeOneOSSix/Info.plist`, localizações, helpers e documentos. Portanto, substituir a árvore da V5 pela árvore antiga ou copiar seus arquivos do app causaria regressão e não foi feito.

## Projeto Xcode e dependências

- Projeto: `ThreeOneOSSix.xcodeproj`.
- Scheme compartilhado: `3106`.
- Produto/app: `3106.app`.
- Bundle ID: `com.tropamaster.app`.
- Deployment target e `MinimumOSVersion`: iOS 16.0.
- Swift: 5.0.
- Dependências: não foram encontrados `Package.swift`, `Package.resolved`, `Podfile`, `Cartfile` ou workspace externo. O projeto não declara pacotes Swift remotos no `project.pbxproj`.
- `CODE_SIGN_STYLE` está como Automatic no projeto; o workflow sobrescreve a assinatura no build (`CODE_SIGNING_ALLOWED=NO`, `CODE_SIGNING_REQUIRED=NO`, identidade vazia), sem exigir segredos Apple.

## Script e automação

`scripts/export_ipa.sh` é um script local para copiar um IPA existente para uma pasta iCloud Drive específica de macOS. Não compila o app e não é apropriado para CI; foi mantido intacto e o workflow constrói/empacota diretamente em runner macOS.

Foi adicionado `.github/workflows/build-unsigned-ipa.yml`, adaptado à raiz, ao scheme, ao produto e ao identificador da V5. Ele valida projeto e scheme, faz parsing Swift, executa `Tests/verify_compile_contracts.sh` e `Tests/run_policy_tests.sh`, compila Release para iOS, verifica o app/IPA e envia o IPA e SHA-256 como artefatos da execução.

## Validações executadas neste ambiente

`Tests/verify_compile_contracts.sh` e `Tests/check_strings_alignment.sh` passaram; as chaves de localização estão alinhadas (1.445 por idioma). A sintaxe dos scripts shell existentes passou em `bash -n`. A árvore final foi comparada com a V5: os 246 arquivos originais estão presentes e inalterados, exceto pela inclusão de um link de documentação no `README.md`; foram adicionados somente o workflow e os dois documentos desta integração.

## Limitações da validação local

Este ambiente é Linux ARM e não tem Xcode, `xcodebuild`, `swift` ou `swiftc`; portanto, a compilação nativa iOS não pode ser executada aqui. A compilação definitiva deve ser verificada pela execução do workflow em runner macOS do GitHub. O artefato produzido pelo workflow é não assinado: para instalar em dispositivo, será necessária uma etapa separada de assinatura com credenciais e provisionamento Apple válidos.
