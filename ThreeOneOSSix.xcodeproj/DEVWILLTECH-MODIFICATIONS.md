# DevWillTech — Manifesto de modificações

Este arquivo acompanha o projeto-fonte atualizado para facilitar a conferência antes do envio ao GitHub.

## Alterações implementadas

- Identidade visual exibida atualizada para DevWillTech.
- Paleta SwiftUI centralizada em preto, grafite, branco e amarelo DevWillTech:
  - `#090909`
  - `#111111`
  - `#171717`
  - `#222222`
  - `#FFC700`
  - `#FFD600`
  - `#EFFF00` como referência de destaque controlado
  - `#F5F5F2` e `#C99B00` no modo claro
- Fundo dinâmico e iluminação da tela de restauração de sessão ajustados para dourado/amarelo.
- Marca visual com raio DevWillTech integrada ao SwiftUI.
- Ícone `AppIcon-1024.png` regenerado com fundo preto/grafite e raio amarelo.
- Assinatura visual atualizada para `Desenvolvido por DevWillTech.`.
- Referências visíveis antigas removidas das telas e localizações verificadas.
- Componentes SwiftUI reutilizáveis criados em `ThreeOneOSSix/views/DesignSystem.swift` e integrados às telas reais: `DevWillTechPrimaryButton` e `DevWillTechSecondaryButton` nos modais; `DevWillTechGlassCard` nos detalhes do patch; `DevWillTechNavigationBar` na navegação inferior; `DevWillTechStatusIndicator` e `DevWillTechInteractiveIcon` no cabeçalho; `DevWillTechAnimatedProgress` no overlay de operação; e `DevWillTechSectionHeader` na listagem de categorias.
- Os botões usam escala de pressionamento aproximada de 0,96 e retorno de 120 ms, a navegação usa transição de 300 ms e os componentes respeitam Reduce Motion e acessibilidade.
- As ações dos componentes continuam chamando os closures originais; nenhuma validação ou estado de patch foi removido.
- Arquivos Swift de telas modificados nesta etapa: `ThreeOneOSSix/views/DesignSystem.swift`, `ThreeOneOSSix/ContentView.swift`, `ThreeOneOSSix/views/SettingsView.swift`, `ThreeOneOSSix/views/PatchProjectsView.swift`, `ThreeOneOSSix/views/PatchProjectEditorView.swift` e `ThreeOneOSSix/views/LogView.swift`.
- Telas alteradas diretamente: catálogo de patches e wallpapers, estados vazio/carregando/busca, detalhe do projeto e regras, criação/edição de projetos, edição de replacement, configurações, logs, navegação autenticada, cabeçalho, confirmação de operação, detalhes de patch e overlay de progresso.
- A tela de injeção efetiva (`PatchOperationOverlay`, em `ContentView.swift`) foi redesenhada diretamente com fundo adaptativo, amarelo `#FFC700`, card de operação, indicador de etapas, progresso baseado no índice real, tipografia hierárquica, glow controlado e respeito a Reduce Motion. Estados, símbolos, mensagens, callbacks e operações originais foram preservados.
- As telas secundárias de arquivo, migração, backup e utilitários continuam usando seus fluxos originais e não foram declaradas como redesenhadas nesta etapa; não alterei suas operações de dados.
- Workflow `.github/workflows/build-unsigned-ipa.yml` configurado para:
  - compilar diretamente o checkout;
  - detectar `.xcodeproj`/`.xcworkspace` e schemes;
  - usar macOS 26/Xcode 26;
  - compilar sem assinatura;
  - gerar IPA e SHA-256 como artefatos;
  - usar `$RUNNER_TEMP` corretamente;
  - não depender de ZIP dentro do repositório.

## Identificadores técnicos preservados

- Bundle ID: `com.tropamaster.app`
- Produto: `3106`
- Scheme: `3106`
- App Group: `group.com.devwilltech.app`
- URL scheme: `threeoneossix`
- Versão: `3.2.5`
- Build: `27`
- Extensões e UTIs `.3106`, `.3105` e `.3106cfg`
- API oficial: `https://devwill-wzlc7f5b.manus.space` (variável `DEVWILLTECH_API_BASE_URL`)

## Limites honestos da validação

- O ambiente atual é Linux e não possui Xcode; a compilação real deve ser executada no GitHub Actions com `macos-26`.
- O código técnico existente de patches/injeção não foi substituído nem alterado para aumentar capacidade de injeção, bypass ou exploração.
- O motor técnico de patches/injeção não foi alterado nesta etapa. Não foi declarada uma otimização de desempenho do motor sem medição e validação real no macOS/dispositivo.
- Validações executadas: ausência de `runner.temp` inválido no workflow, sintaxe Bash dos 9 blocos `run`, presença dos oito símbolos SwiftUI, invariantes técnicos e integridade do ZIP com `unzip -tq`.
- Não foram executados `xcodebuild`, testes de UI, testes em dispositivo, testes de injeção, comparação de tempos ou capturas de tela, conforme a decisão de deixar a compilação para o GitHub Actions.
- O manifesto não substitui a execução do workflow; ele documenta exatamente o que foi alterado no fonte entregue.

## Auditoria pós-IPA — 21/11/2026

A IPA anterior instalada pelo usuário foi comparada com o checkout atualizado e permaneceu visualmente antiga porque foi compilada a partir de uma revisão anterior do projeto, não deste checkout. O checkout recebido não contém `.git`, portanto o hash retrospectivo daquela execução não pode ser recuperado localmente.

A correção aplicada foi elevar o build para `3.2.5 (26)`, fixar `DevWillTech` no cabeçalho da tela real de entrada autenticada e adicionar ao workflow uma auditoria obrigatória que registra `git rev-parse HEAD`, `GITHUB_SHA`, hashes das telas SwiftUI e falha se a UI antiga for encontrada.


## Identidade Tropa Master — atualização de Bundle ID

- Nome de exibição e nome do produto no iOS: `Tropa Master`.
- Bundle ID atualizado para `com.tropamaster.app` nas duas configurações de build.
- Identificadores UTI dos arquivos de pacote/configuração e identificador do URL handler atualizados para o novo namespace.
- Esquemas de URL existentes (`threeoneossix` e `threeoneosfive`) mantidos para compatibilidade com fluxos de importação existentes.
- App Group `group.com.devwilltech.app` mantido como entitlement legado para não trocar silenciosamente o espaço compartilhado de dados. O perfil de assinatura precisa autorizar esse grupo; ferramentas de sideload podem reescrever o entitlement conforme o método de assinatura.
- Listas de proteção de segurança atualizadas para reconhecer o novo Bundle ID do próprio aplicativo.
- Nenhum código de funcionalidades, operações, telas ou integração remota foi removido nesta alteração.
