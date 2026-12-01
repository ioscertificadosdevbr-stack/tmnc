# DevWillTech — otimização e identidade visual

## Otimização real do motor
- Adicionado cache persistente do projeto já decodificado, indexado pelo ID do pacote e pelo SHA-256 esperado.
- Em ativações posteriores (inclusive após fechar e reabrir o app), o motor tenta reutilizar o projeto preparado em vez de inspecionar e decodificar novamente o pacote.
- O projeto recuperado é decodificado fora da thread principal, limitado a 50 MiB e validado novamente com `PatchPackageCodec.validate` antes de chegar à transação nativa.
- O cache só é gravado para pacotes sem senha. Pacotes protegidos continuam no fluxo de senha existente.
- A verificação SHA-256 do pacote, a autorização remota, o backup, o journal transacional e o rollback foram preservados.

## Identidade visual e legibilidade
- O título do Tutorial e os títulos dos passos usam amarelo quente da identidade DevWillTech.
- A numeração e os rótulos de destaque usam dourado/amarelo.
- O texto corrido usa cor neutra adaptativa, mais legível em modo claro e escuro.
- O corpo do tutorial passou de 11 para 12 pt, com espaçamento de linha ligeiramente maior.
- As cores são adaptadas automaticamente ao esquema claro/escuro; o texto corrido não é amarelo para evitar perda de contraste.

## Validação
- Análise sintática Swift executada com `swiftc -frontend -parse` nos arquivos alterados: aprovada.
- Não foi possível executar build/compilação IPA neste ambiente, pois não há Xcode/iOS SDK disponível.
- O ganho de tempo deve ser medido em aparelho real. A otimização afeta principalmente reativações de pacotes já preparados; não promete acelerar a primeira ativação nem o tempo de resposta do servidor.
