# Tropa Master — atualização segura do aplicativo V5

## Base utilizada

A atualização foi aplicada sobre o projeto V5 (`mobile-ios/`), não sobre o projeto antigo. O projeto antigo foi consultado somente para comparação estática.

## Alterações realizadas

- Nome exibido pelo iOS alterado para **Tropa Master**.
- Textos localizados de título, boas-vindas e sobre atualizados para Tropa Master (português e inglês).
- Descrições de documentos/fotos e nomes apresentados nos tipos de arquivo atualizados.
- Rótulo de acessibilidade da marca e nome do repositório de prévia atualizados.
- Adicionado diagnóstico HTTP da API de licenças: rota, status e código de erro. Nenhuma chave, token ou corpo de autenticação é registrado.
- Mantidos os efeitos visuais já existentes, incluindo as nuvens douradas animadas na tela de entrada.
- Mantidos os contratos técnicos da API, bundle identifier, headers de autenticação e caminhos de armazenamento existentes para não quebrar compatibilidade nem invalidar dados locais.

## Comparação estática do mecanismo de aplicação

Os arquivos `DevicePatchService.swift` e `PatchTransaction.swift` são idênticos entre o projeto antigo e a V5 (mesmos SHA-256). Portanto, a comparação não apontou diferença nesses dois componentes centrais. As diferenças relevantes estão no `RemoteIntegration.swift`, principalmente no fluxo de licença, bootstrap, autorização e recuperação de pacotes.

## HTTP 403

O servidor incluído no projeto V5 retorna HTTP 403 em situações de licença expirada, suspensa, bloqueada ou revogada; o bootstrap também retorna 403 quando o token corresponde a uma licença sem estado ativo. O log `[LICENSE DIAG]` agora identifica a rota e o código que a API devolveu, sem expor credenciais. O app não ignora nem contorna essa resposta.

## Catálogo local

O manifesto V5 `ThreeOneOSSix/EmbeddedPatches/manifest.json` está vazio (`patches: []`). O carregador local já existe, mas não há pacote registrado no projeto. O arquivo `ANTENA-FORTE.3105` não foi incorporado nem ativado: o pedido associa esse pacote a um injetor/assistência de mira, e não posso implementar ou habilitar esse mecanismo. A estrutura existente de carregamento local foi preservada sem inserir um payload executável.

## Limitações de validação

Esta atualização foi feita em ambiente Linux. Não há Xcode nem `xcodebuild` disponível aqui; portanto, não foi possível produzir IPA, executar build iOS assinado ou validar em iPhone. A entrega é o projeto-fonte atualizado para abrir no Xcode.
