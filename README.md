# Arcade Neon (Tema + Mascote) — Mod para Google Antigravity

Plugin de tema escuro **Arcade Neon** com mascote pixel-art reativo para o **Google Antigravity** no Windows.

## Estados do Mascote

| Situação | Comportamento Visual |
| :--- | :--- |
| **Tela inicial (`New Conversation`) em repouso** | Balão com ícone de livro em pixel-art exibindo frases rotativas de filósofos e clássicos da literatura (48 citações reais em `data/quotes.json`, sem repetição recente). |
| **Chat em repouso (0s – 20s)** | Mascote calmo pousado sobre a barra de digitação, sem balão de texto para não cobrir as mensagens. |
| **Chat ocioso após 20 segundos** | Mascote abre sorriso feliz (`^ ^`), começa a dançar e solta notas musicais animadas em pixel-art. |
| **Usuário digitando** | Detecta atividade de teclado com a janela do Antigravity em foco (sem ler nenhuma tecla) e muda instantaneamente para **`matutando...`** em ciano. |
| **IA respondendo** | Muda para **`pensando...`** em amarelo vibrante durante o processamento do agente. |

---

## Como instalar em outro Antigravity (Windows)

O Antigravity carrega plugins globais automaticamente da pasta:
`%USERPROFILE%\.gemini\config\plugins\arcade-neon-theme`

### Opção 1 — 1 Comando no PowerShell (sem precisar de Git, se o repositório for público)
Abra o **PowerShell** no outro computador e rode:

```powershell
irm https://raw.githubusercontent.com/PE5CY/arcade-neon-theme/main/install.ps1 | iex
```

### Opção 2 — Via Git ou GitHub CLI (`gh`) (funciona em repositório público ou privado)
Clone diretamente para a pasta de plugins do Antigravity e rode o `install.ps1` para gerar os SVGs iniciais:

```powershell
# Usando Git:
git clone https://github.com/PE5CY/arcade-neon-theme.git "$HOME\.gemini\config\plugins\arcade-neon-theme"
powershell -ExecutionPolicy Bypass -File "$HOME\.gemini\config\plugins\arcade-neon-theme\install.ps1"

# Ou usando GitHub CLI (gh):
gh repo clone PE5CY/arcade-neon-theme "$HOME\.gemini\config\plugins\arcade-neon-theme"
powershell -ExecutionPolicy Bypass -File "$HOME\.gemini\config\plugins\arcade-neon-theme\install.ps1"
```

### Opção 3 — Download Manual do `.zip` (sem Git)
1. Nesta página do GitHub, clique em **Code → Download ZIP** e extraia a pasta.
2. Abra o PowerShell dentro da pasta extraída (ou clique com botão direito em `install.ps1` → *Executar com o PowerShell*):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

---

## Como ativar o tema após instalar

1. Abra (ou reinicie) o **Google Antigravity**.
2. Vá em **Settings → Appearance → Preset** e selecione **`Arcade Neon`**  
   *(ou abra **Plugins → Installed → Arcade Neon (Tema + Mascote)** e clique em **Apply**)*.
3. Abra **New Conversation** ou qualquer chat para ver o mascote em ação!

---

## Personalizando as frases filosóficas

As 48 citações ficam em [`data/quotes.json`](./data/quotes.json) em UTF-8:

```json
[
  {
    "quote": "A felicidade da sua vida depende da qualidade dos seus pensamentos.",
    "source": "Marco Aurélio • Meditações"
  }
]
```

Basta adicionar ou editar itens mantendo o formato `{ "quote": "...", "source": "..." }`.

---

## Como desinstalar

```powershell
powershell -ExecutionPolicy Bypass -File "$HOME\.gemini\config\plugins\arcade-neon-theme\uninstall.ps1"
```

---

## Privacidade & Segurança do Observador de Digitação

O script [`hooks/arcade-typing-watcher.ps1`](./hooks/arcade-typing-watcher.ps1) **não captura nem lê teclas** (não é keylogger): ele apenas compara o contador global de tempo ocioso do Windows (`GetLastInputInfo`) com a posição/botões do mouse quando a janela do Antigravity está em primeiro plano, e encerra sozinho assim que o Antigravity é fechado.
