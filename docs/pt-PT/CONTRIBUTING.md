<div align="center">

# Como contribuir para o Streak

Correções de erros, funcionalidades ou uma issue bem escrita: tudo ajuda.

</div>

> [!NOTE]
> **Vieste só para traduzir?** Não precisas de nada disto.
>Vai para [**TRANSLATING.md**](TRANSLATING.md), sem precisar programar.

---

## Regras básicas

| | |
|---|---|
| **Correção pequena** | Basta abrir um pull request. |
| **Funcionalidade ou mudança de comportamento** | Abre primeiro uma issue, para combinarmos o rumo antes de gastares um serão nisso. |
| **Erro** | Os [modelos de issue](../../.github/ISSUE_TEMPLATE) pedem a versão da aplicação e o dispositivo: essas duas respostas evitam toda a adivinhação. |

O Streak é pequeno de propósito e tem **zero internet**: a aplicação nunca se liga
à rede e, no Android, nem sequer pede a permissão de internet. Tudo o que
precise de ligação, como sincronização, cópias de segurança na nuvem, contas, análise de
dados ou anúncios, está fora do âmbito, mesmo como opção.

---

## Trabalhar numa issue

Comenta na issue para usar estes comandos:

| Comando | O que faz |
|---|---|
| `/claim` | Pede para trabalhar na issue. |
| `/unclaim` | Desiste, para que outra pessoa possa assumir. |

**Ninguém é designado até o responsável pelo projeto aprovar a issue** com `/approved`, não
importa quantos pedidos ou comentários ela tenha. Depois de aprovada, a primeira
pessoa que a pediu é designada automaticamente (o responsável também pode
escolher alguém diretamente), e pedidos posteriores numa issue aprovada e sem
responsável são atribuídos de imediato. Se uma issue não for aprovada, ninguém vai
trabalhar nela.

O Streak é feito por um estudante, por isso as revisões podem demorar um pouco.
Obrigado pela paciência!

---

## Preparar o ambiente

```bash
git clone https://github.com/InlitX/streak.git
cd streak
flutter pub get     # também gera o código de localização
flutter run
```

Vais precisar do Flutter SDK 3.41.9 (versões mais recentes não compilam), do Android SDK e do JDK 17. O Streak
é compatível com Android 9 (API 28) e superior.

Antes de abrir um pull request, garante que estes dois comandos passam:

```bash
flutter analyze     # nenhum problema
flutter test        # todos a passar
```

Se mexeres em **conclusões, sequências, agendamento ou importadores**,
adiciona um teste: é aí que uma regressão silenciosa corrompe o histórico real
de alguém.

---

## Bom saber

Cinco armadilhas que já apanharam este código, e nenhuma falha de forma evidente.

- **Percorrer datas exige um limite.** Os hábitos a evitar estão *limpos por
  predefinição*, por isso um ciclo que volta dia a dia precisa parar no `createdAt` do
  hábito. Sem limite, ele congela a aplicação.
- **Nunca descartes um `TextEditingController` logo a seguir a `await showDialog`.**
  O future é concluído quando o diálogo *começa* a fechar, enquanto o campo
  ainda está montado e a ser reconstruído. Mantém-no num `State`.
- **Nunca deixes o R8 renomear o plugin de notificações.** O
  `flutter_local_notifications` guarda os alarmes agendados como JSON escrito
  pelo Gson, que usa os *nomes dos campos*. Builds de release são ofuscados,
  por isso um build que renomeie esses campos não consegue ler o que o anterior
  gravou: todo o armazenamento falha com
  `Expected BEGIN_ARRAY but was BOOLEAN`, o boot receiver não restaura nada e
  nenhum lembrete volta a tocar. O `android/app/proguard-rules.pro` mantém
  `com.dexterous.**`; não removas essa regra e testa os lembretes depois de mexeres
  em qualquer coisa de `android/app/build.gradle.kts`.
- **Agenda os lembretes antes de sincronizar os widgets.** Antes, guardar um
  hábito sincronizava primeiro os widgets do ecrã principal e reagendava por
  último; fechar a aplicação logo após guardar matava o lembrete. Tudo o que precisa
  sobreviver à saída do utilizador vem primeiro, e o formulário aguarda a gravação
  antes de fechar.
- **O Glance desenha apenas os 10 primeiros filhos** de um `Row` ou `Column`:
  não dá erro, só aparece meio widget. Divide o que for maior em blocos e executa
  `flutter clean` após mudanças em Kotlin, ou continuarás a testar a versão
  antiga.

---

## O código

**Flutter + Dart**, estado com `provider`, armazenamento com `hive_ce`, gráficos
com `fl_chart`, widgets de ecrã principal em Kotlin com Jetpack Glance.

As funcionalidades são autocontidas: cada uma tem os seus modelos, controllers,
páginas e widgets. Tudo o que altera as conclusões de um hábito fica em
`CompletionOps`, chamado tanto pela interface quanto pelos widgets.

<details>
<summary><b>Estrutura de pastas</b></summary>

```
lib/
├── main.dart       Ponto de entrada da aplicação e callback dos widgets
├── app/            Estrutura da aplicação, navegação, temas
├── core/           Armazenamento, datas, ícones, rotas, widgets partilhados
├── l10n/           Ficheiros de tradução (fonte da verdade)
├── features/       habits · statistics · focus · settings · onboarding
└── services/       Notificações, widgets, cópias de segurança, importação, ícone

android/            Projeto Android e os widgets Glance
fastlane/           Ficha da loja e changelogs, lidos pelo F-Droid
screenshots/        Capturas usadas nos READMEs e nas lojas
test/               Testes unitários
```

</details>

**Estilo:** segue o código à volta. Os comentários são raros de propósito:
prefere um nome que se explique sozinho. Todo texto visível ao utilizador vai em
`lib/l10n/app_en.arb` e é usado com `context.l10n.your_key`; deixa os outros
idiomas para o [Weblate](https://hosted.weblate.org/engage/streak/) e nunca
mudes o nome de uma chave existente, ou as traduções dela se perdem em todos os
idiomas.

> [!NOTE]
>Versões, tags, assinatura e publicação ficam a cargo do responsável: nunca aumentes a
>versão nem envies uma tag num pull request. O CI compila cada PR para verificar.

---

<div align="center">

Ao contribuir, concordas que o teu trabalho será distribuído sob a
[GNU GPLv3](LICENSE) do projeto.

</div>
