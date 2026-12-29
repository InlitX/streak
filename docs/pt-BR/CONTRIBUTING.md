<div align="center">

# Como contribuir com o Streak

Correções de bugs, funcionalidades ou uma issue bem escrita: tudo ajuda.

</div>

> [!NOTE]
> **Veio só para traduzir?** Você não precisa de nada disto.
>Vá para [**TRANSLATING.md**](TRANSLATING.md), sem precisar programar.

---

## Regras básicas

| | |
|---|---|
| **Correção pequena** | É só abrir um pull request. |
| **Funcionalidade ou mudança de comportamento** | Abra antes uma issue, para combinarmos o rumo antes de você gastar uma noite nisso. |
| **Bug** | Os [modelos de issue](../../.github/ISSUE_TEMPLATE) pedem a versão do app e o aparelho: essas duas respostas evitam toda a adivinhação. |

O Streak é pequeno de propósito e tem **zero internet**: o app nunca se conecta
à rede e, no Android, nem sequer pede a permissão de internet. Tudo o que
precise de conexão, como sincronização, backup na nuvem, contas, análise de
dados ou anúncios, está fora do escopo, mesmo como opção.

---

## Trabalhando em uma issue

Comente na issue para usar estes comandos:

| Comando | O que faz |
|---|---|
| `/claim` | Pede para trabalhar na issue. |
| `/unclaim` | Desiste, para que outra pessoa possa assumir. |

**Ninguém é designado até o mantenedor aprovar a issue** com `/approved`, não
importa quantos pedidos ou comentários ela tenha. Depois de aprovada, a primeira
pessoa que a pediu é designada automaticamente (o mantenedor também pode
escolher alguém diretamente), e pedidos posteriores em uma issue aprovada e sem
responsável são atribuídos na hora. Se uma issue não for aprovada, ninguém vai
trabalhar nela.

O Streak é feito por um estudante, então as revisões podem demorar um pouco.
Obrigado pela paciência!

---

## Preparando o ambiente

```bash
git clone https://github.com/InlitX/streak.git
cd streak
flutter pub get     # também gera o código de localização
flutter run
```

Você vai precisar do Flutter SDK 3.41.9 (versões mais novas não compilam), do Android SDK e do JDK 17. O Streak
é compatível com Android 9 (API 28) e superior.

Antes de abrir um pull request, deixe estes dois comandos passando:

```bash
flutter analyze     # nenhum problema
flutter test        # todos passando
```

Se você mexer em **conclusões, sequências, agendamento ou importadores**,
adicione um teste: é aí que uma regressão silenciosa corrompe o histórico real
de alguém.

---

## Bom saber

Cinco armadilhas que já pegaram este código, e nenhuma falha de forma evidente.

- **Percorrer datas exige um limite.** Os hábitos a evitar são *limpos por
  padrão*, então um loop que volta dia a dia precisa parar no `createdAt` do
  hábito. Sem limite, ele congela o app.
- **Nunca descarte um `TextEditingController` logo depois de `await showDialog`.**
  O future é concluído quando o diálogo *começa* a fechar, enquanto o campo
  ainda está montado e sendo reconstruído. Deixe-o em um `State`.
- **Nunca deixe o R8 renomear o plugin de notificações.** O
  `flutter_local_notifications` guarda os alarmes agendados como JSON escrito
  pelo Gson, que usa os *nomes dos campos*. Builds de release são ofuscados,
  então um build que renomeie esses campos não consegue ler o que o anterior
  gravou: todo o armazenamento falha com
  `Expected BEGIN_ARRAY but was BOOLEAN`, o boot receiver não restaura nada e
  nenhum lembrete volta a tocar. O `android/app/proguard-rules.pro` mantém
  `com.dexterous.**`; não remova essa regra e teste os lembretes depois de mexer
  em qualquer coisa de `android/app/build.gradle.kts`.
- **Agende os lembretes antes de sincronizar os widgets.** Antes, salvar um
  hábito sincronizava primeiro os widgets da tela inicial e reagendava por
  último; fechar o app logo após salvar matava o lembrete. Tudo o que precisa
  sobreviver à saída do usuário vem primeiro, e o formulário aguarda a gravação
  antes de fechar.
- **O Glance desenha apenas os 10 primeiros filhos** de um `Row` ou `Column`:
  não dá erro, só aparece meio widget. Divida o que for maior em blocos e rode
  `flutter clean` após mudanças em Kotlin, ou você continuará testando a versão
  antiga.

---

## O código

**Flutter + Dart**, estado com `provider`, armazenamento com `hive_ce`, gráficos
com `fl_chart`, widgets de tela inicial em Kotlin com Jetpack Glance.

As funcionalidades são autocontidas: cada uma tem seus modelos, controllers,
páginas e widgets. Tudo o que altera as conclusões de um hábito fica em
`CompletionOps`, chamado tanto pela interface quanto pelos widgets.

<details>
<summary><b>Estrutura de pastas</b></summary>

```
lib/
├── main.dart       Ponto de entrada do app e callback dos widgets
├── app/            Estrutura do app, navegação, temas
├── core/           Armazenamento, datas, ícones, rotas, widgets compartilhados
├── l10n/           Arquivos de tradução (fonte da verdade)
├── features/       habits · statistics · focus · settings · onboarding
└── services/       Notificações, widgets, backup, importação, ícone do app

android/            Projeto Android e os widgets Glance
fastlane/           Ficha da loja e changelogs, lidos pelo F-Droid
screenshots/        Capturas usadas nos READMEs e nas lojas
test/               Testes unitários
```

</details>

**Estilo:** siga o código ao redor. Os comentários são raros de propósito:
prefira um nome que se explique sozinho. Todo texto visível ao usuário vai em
`lib/l10n/app_en.arb` e é usado com `context.l10n.your_key`; deixe os outros
idiomas para o [Weblate](https://hosted.weblate.org/engage/streak/) e nunca
renomeie uma chave existente, ou as traduções dela se perdem em todos os
idiomas.

> [!NOTE]
>Versões, tags, assinatura e publicação ficam com o mantenedor: nunca aumente a
>versão nem envie uma tag em um pull request. O CI compila cada PR para verificar.

---

<div align="center">

Ao contribuir, você concorda que seu trabalho será distribuído sob a
[GNU GPLv3](LICENSE) do projeto.

</div>
