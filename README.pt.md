<!-- Idioma: Português · [English](README.md) -->

# 🧹 macbroom

> **Destrave e limpe o macOS — com segurança e sempre reversível.**

![Plataforma](https://img.shields.io/badge/plataforma-macOS%2013%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-6-orange?logo=swift)
![Licença](https://img.shields.io/badge/licença-MIT-blue)
![Status](https://img.shields.io/badge/status-alpha-yellow)

O `macbroom` encontra o que está deixando teu Mac lento e limpa — caches, logs,
lixo, itens pesados que abrem no boot — com uma rede de segurança que a maioria
das ferramentas não tem: **toda mudança é pré-visualizada, tem backup e pode ser
desfeita.** Nada é destruído sem volta.

É uma ferramenta de linha de comando nativa em Swift, movida por um **catálogo
declarativo** de ações de limpeza. Contribuir é editar dados (YAML), não código.

> **Por que mais uma?** O [privacy.sexy](https://github.com/undergroundwires/privacy.sexy)
> é ótimo em privacidade, mas quase não tem conteúdo de *performance / debloat*
> pra macOS. O macbroom pega a ideia genial — um catálogo de ações reversíveis
> movido a dados — e mira direto em **Macs lentos e entupidos**, feito nativamente
> em Swift e com licença MIT.

---

## ✨ A rede de segurança (a essência)

Toda ação passa pelos mesmos quatro passos — o caminho fácil nunca é o destrutivo:

```
1. PREVIEW  →  mostra exatamente o que mudaria (nada é tocado)
2. BACKUP   →  copia os arquivos afetados pra ~/.macbroom/backups/<id-do-run>/
3. APPLY    →  executa a mudança
4. JOURNAL  →  registra pra o `undo` funcionar — mesmo dias depois, em outra sessão
```

- **Dry-run por padrão.** Comandos que alteram pré-visualizam primeiro; mudar de
  verdade exige um `--yes` explícito ou confirmação interativa.
- **Undo entre sessões.** O journal fica em disco, então o `macbroom undo`
  funciona muito tempo depois.
- **Sem shell arbitrário.** O catálogo só pode escolher de um conjunto fixo e
  auditado de estratégias — é isso que torna a garantia de backup/undo sólida.
- **Honesto sobre o irreversível.** Ações que realmente não dão pra desfazer são
  marcadas como tal e avisam antes de rodar.

---

## 🚀 Instalação

Requer macOS 13+ e um toolchain Swift 6 (Xcode ou os Command Line Tools).

```bash
git clone https://github.com/Enio11/macbroom.git
cd macbroom
swift build -c release

# o binário fica aqui:
.build/release/macbroom --help
```

> O tap do Homebrew (`brew install macbroom`) está no roadmap.

---

## 🧑‍💻 Uso

```bash
# Ver o que tem no catálogo
macbroom list

# Dry-run: mostra o que a ação FARIA (só leitura, não muda nada)
macbroom preview clear-user-caches

# Aplicar — pede confirmação e faz backup de tudo antes
macbroom apply clear-user-caches

# Mudou de ideia? Desfaz o último run (restaura do backup)
macbroom undo --last

# ...ou desfaz um run específico pelo id
macbroom undo <id-do-run>
```

Flags úteis:

| Flag | Efeito |
| --- | --- |
| `--dry-run` | Só pré-visualiza; não muda nada (postura segura padrão). |
| `--yes` / `-y` | Pula a confirmação (pra scripts). |
| `--lang pt` | Força o idioma (senão detecta do sistema). |

### Teste com segurança em 20 segundos

Isto roda o ciclo completo **apply → undo** num sandbox descartável — teu Mac real
nunca é tocado:

```bash
SANDBOX=/tmp/macbroom-demo
mkdir -p "$SANDBOX/junk" "$SANDBOX/actions"
echo ola > "$SANDBOX/junk/a.txt"
cat > "$SANDBOX/actions/cleanup.yaml" <<'YAML'
- id: clear-demo-junk
  title: { en: "Clear demo junk", pt: "Limpar lixo de teste" }
  risk: standard
  docs: { en: "Deletes demo files.", pt: "Apaga arquivos de teste." }
  strategy:
    type: delete-paths
    paths: [ "/tmp/macbroom-demo/junk/*" ]
YAML

cd "$SANDBOX"
macbroom apply clear-demo-junk --yes   # faz backup + apaga
ls junk                                # → vazio
macbroom undo --last                   # restaura do backup
ls junk                                # → a.txt de volta 🎉
```

---

## 🧩 Como o catálogo funciona

As ações são **dados**, não código. Cada uma é uma entrada YAML que escolhe uma de
um conjunto pequeno e fechado de estratégias:

```yaml
- id: clear-user-caches
  title: { en: "Clear user caches", pt: "Limpar caches do usuário" }
  risk: standard          # safe · standard · aggressive
  docs:
    en: "Removes ~/Library/Caches. Apps rebuild these; frees space and can fix freezes."
    pt: "Remove ~/Library/Caches. Os apps recriam; libera espaço e pode resolver travamentos."
  strategy:
    type: delete-paths    # a estratégia — implementada uma vez, em Swift, com backup+undo
    paths: [ "~/Library/Caches/*" ]
```

O motor (`MacBroomKit`) implementa cada *estratégia* uma única vez — com backup e
restauração corretos — e centenas de *ações* podem reusá-la. Como o conjunto de
estratégias é pequeno e fechado, a rede de segurança é auditável.

Todo texto voltado ao usuário é bilíngue (`en` / `pt`); o macbroom escolhe o
idioma pelo teu sistema, ou pelo `--lang`.

**Adicionar uma ação** costuma ser só algumas linhas de YAML — sem Swift.

---

## 🏗️ Arquitetura

```
CLI (macbroom)                     ← fino: só liga os argumentos ao motor
   │
MacBroomKit  (o motor, puro e testável)
   ├── Catalog     — carrega YAML → Action
   ├── Action      — preview / apply  (delete-paths hoje; mais vindo)
   ├── SafetyKit   — preview · backup · journal · undo
   ├── Journal     — registro em disco de cada run (permite undo entre sessões)
   └── BackupStore — copia arquivos antes de serem tocados
```

O motor não sabe que a CLI existe. Um futuro **app SwiftUI para leigos** (fase 2)
vai plugar exatamente no mesmo `MacBroomKit`.

---

## 🗺️ Roadmap

- [x] **Fundação** — motor + rede de segurança + `delete-paths` + CLI (`list` / `preview` / `apply` / `undo`)
- [ ] Mais estratégias — `defaults-write`, desabilitar login items, descarregar launch agents
- [ ] **Diagnóstico** — `macbroom scan`: um raio-x do que está deixando o Mac lento (CPU / RAM / disco / boot), com ações sugeridas
- [ ] Desinstalar bloatware com detecção de sobras
- [ ] Tap do Homebrew
- [ ] Fase 2 — app SwiftUI nativo sobre o mesmo motor

---

## 🤝 Contribuindo

- **Nova ação de limpeza?** Adicione uma entrada YAML no catálogo com texto em
  `en` e `pt` e uma estratégia existente. A suíte de testes valida cada entrada.
- **Nova estratégia ou trabalho no motor?** Fica em `Sources/MacBroomKit/`, sempre
  atrás da rede de segurança de backup/undo.
- Rode os testes com `swift test`.

Issues e PRs são bem-vindos.

---

## 📄 Licença

[MIT](LICENSE) © Enio Macedo
