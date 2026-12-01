# Variante DevWillTech sem 3106 no Bundle ID

- **Bundle ID:** `com.tropamaster.app`
- **App Group:** `group.com.devwilltech.app`
- **Workflow:** `.github/workflows/build-unsigned-ipa.yml`

O workflow compila o scheme `3106` em runner macOS do GitHub Actions e gera um IPA **sem assinatura**. Para instalar/distribuir essa variante, cadastre `com.tropamaster.app` como App ID na sua equipe Apple, habilite o App Group `group.com.devwilltech.app` e use um perfil de provisionamento/assinatura que inclua ambos. Sem esse perfil correspondente, o projeto pode compilar, mas o iOS não aceitará a instalação assinada.

A troca do Bundle ID cria uma identidade de instalação separada: o iOS não tratará essa versão como atualização de `com.qingtang.3106`, e preferências/dados privados do app não são migrados automaticamente. As extensões de arquivo legadas `.3106`, `.3105` e `.3106cfg` foram mantidas para continuar reconhecendo pacotes existentes; elas não fazem parte do Bundle ID.