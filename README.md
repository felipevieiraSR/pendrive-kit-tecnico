# Pendrive Kit Técnico (Ventoy + Diagnóstico + Windows Unattended + Pós-Formatação Offline)

Toolkit completo para transformar qualquer pendrive USB (**16 GB**, **32 GB** ou **64 GB+**) em uma **estação portátil de diagnóstico, resgate e instalação do Windows**, mantendo uma partição separada para arquivos pessoais e ferramentas.

### Perfis de Capacidade Automáticos (`Setup_Pendrive.bat`)
| Perfil | Pendrive | `Ventoy` (exFAT) | `Arquivos Pessoais` (NTFS) | O que entra |
| :--- | :--- | :--- | :--- | :--- |
| **Compacto** | **16 GB** | ~12,5 GB | ~2 GB | Hiren's PE + MemTest86+ + GParted (~4,6 GB) + **1 ISO Windows** + Kit Offline + Drivers Wi-Fi/LAN/Storage (~1 GB) |
| **Médio** | **32 GB** | ~21 GB | ~8 GB | Hiren's PE + MemTest86+ + Rescuezilla + GParted (~6,1 GB) + **1–2 ISOs Windows** + Kit Offline completo |
| **Completo** | **64 GB+** | ~30 GB | ~28 GB | Todas as 5 ISOs (inclui Linux Mint Xfce) + **2–3 ISOs Windows** + Kit Offline + Drivers completos (~2,5 GB) |

---

## O que este projeto entrega

### 1. Particionamento Dual no Pendrive
| Partição | Sistema | Função |
| :--- | :--- | :--- |
| **1. `Ventoy`** | `exFAT` | Menu multiboot com ISOs de diagnóstico e Windows + `ventoy.json` + `autounattend` |
| **2. `VTOYEFI`** | `FAT` (32 MB) | Bootloader UEFI com suporte a **Secure Boot** *(selecione `Partition 2` na BIOS)* |
| **3. `Arquivos Pessoais`** | `NTFS` | Invisível no menu de boot do Ventoy; guarda o `Kit_Tecnico` 100% offline e seus arquivos |

### 2. Ferramentas de Boot (`Ventoy`)
- **Hiren's BootCD PE x64** — Ambiente Windows PE para resgate de dados, reset de senha, reparo de boot e testes.
- **MemTest86+ / PassMark MemTest86** — Diagnóstico profundo de memória RAM.
- **Rescuezilla** — Clonagem e backup completo de SSD/HD.
- **GParted Live** — Editor avançado de partições.
- **Linux Mint Xfce Live** — Teste de hardware (Wi-Fi, som, GPU, SSD) fora do Windows.
- **Windows Unattended (`win-tech-debloat.xml`)**:
  - Mantém a **escolha manual de edição e disco/partição** (segurança contra perda de dados).
  - Bypass automático de TPM 2.0, Secure Boot, RAM, CPU e conta Microsoft (`BypassNRO`).
  - Desativa criptografia automática do BitLocker, configura PT-BR/ABNT2 e remove *bloatware* no 1º login.
  - Detecta o pendrive conectado no 1º login e abre o `Iniciar_Kit_Tecnico.bat` automaticamente.

### 3. Kit Técnico no Windows (`Iniciar_Kit_Tecnico.bat`)
- **Raio-X Automático de Hardware & Compatibilidade:** placa-mãe, BIOS, Secure Boot, TPM, chave OEM na BIOS, suporte da CPU a `SSE4.2/POPCNT`, RAM/Single-Channel, saúde S.M.A.R.T. dos discos, saúde real da bateria (%) e dispositivos sem driver (`Código 28/43/10`) com `Hardware ID`.
- **`[1]` Piloto Automático 100% Offline:** identifica e instala drivers compatíveis (Wi-Fi, LAN, Storage, Chipset, USB, Touchpad) via **SDIO** + instala silenciosamente **VC++ 2015–2022 (x64/x86), .NET 8, 7-Zip, SumatraPDF, VLC e Chrome**.
- **`[4]` Portáteis Offline:** CrystalDiskInfo, CrystalDiskMark, CPU-Z, WizTree, Sysinternals Suite (`Autoruns64`, `Process Explorer`), AdwCleaner e suporte a Antigravity portátil.
- **`[5]` Reparo Windows & Rede:** Flush DNS, Winsock reset, `DISM` e `SFC /scannow`.
- **`[6]` Sincronizador Offline do SDIO:** baixa/atualiza via `aria2c` os pacotes offline essenciais (~2,5 GB) para o pendrive.
- **`[7]` Teste Rápido de Estresse (~60s):** stress multi-core de CPU com checagem matemática, teste de integridade/banda da RAM (`bit-flips`) e benchmark `WriteThrough` do disco `C:`.
- **Drivers Intel RST VMD (8ª à 15ª+ Gen):** extraídos em `Kit_Tecnico\00_Drivers_Boot_NVMe\` para carregar no instalador do Windows quando o SSD NVMe não aparecer.

### 4. Modo Especial dentro do Hiren's BootCD PE (`Menu_Hirens_WinPE.bat`)
Ao abrir o mesmo `Iniciar_Kit_Tecnico.bat` dentro do Hiren's, ele detecta o ambiente WinPE automaticamente e abre um menu em CMD puro com:
- Ativação de Wi-Fi/Rede offline dentro do Hiren's via SDIO
- Atalhos para CrystalDisk, WizTree, CPU-Z e Autoruns (*Analyze Offline System*)
- Reparo offline (`CHKDSK /f` + `SFC /offwindir`) e reconstrução de boot UEFI (`BCDBOOT /f UEFI`)

---

## Como usar (para criar seu próprio pendrive)

1. Clone ou baixe este repositório:
   ```powershell
   git clone https://github.com/felipevieiraSR/pendrive-kit-tecnico.git
   ```
2. Plugue um pendrive USB (**16 GB, 32 GB ou 64 GB+**) — **todos os dados dele serão apagados**.
3. Execute **`Setup_Pendrive.bat`** como Administrador e siga as instruções na tela.
4. Baixe suas ISOs oficiais do Windows (Windows 11 / Windows 10) e cole na pasta `ISOs\Windows\` da partição `Ventoy`.
5. *(Opcional)* No Windows, abra `Iniciar_Kit_Tecnico.bat` → Opção **`[6]`** para baixar a base offline de drivers Wi-Fi/LAN/Storage (~2,5 GB) do SDIO para o pendrive.

---

## Como dar boot na BIOS
1. Abra o **Boot Menu** da placa-mãe (`F8`, `F11`, `F12` ou `Esc`).
2. Selecione **`UEFI: <Seu Pendrive>, Partition 2`**.
3. Na primeira vez em um PC com **Secure Boot** ativo, se aparecer `Verification failed: (0x1A) Security Violation`:
   `OK` → `Enroll key from disk` → `VTOYEFI` → `ENROLL_THIS_KEY_IN_MOKMANAGER.cer` → `Continue` → `Yes` → `Reboot`.

---

## Estrutura do Repositório

```text
pendrive-kit-tecnico/
├── Setup_Pendrive.bat              # Lançador do instalador automático
├── Setup_Pendrive.ps1              # Particiona USB, instala Ventoy e baixa ferramentas oficiais
├── boot/                           # Arquivos copiados para a partição Ventoy (exFAT)
│   ├── ventoy/ventoy.json
│   ├── autounattend/win-tech-debloat.xml
│   └── ISOs/Windows/LEIA-ME_WINDOWS.txt
└── kit/                            # Arquivos copiados para a partição Arquivos Pessoais (NTFS)
    ├── Iniciar_Kit_Tecnico.bat
    ├── LEIA-ME_TUTORIAL_PENDRIVE.txt
    └── Kit_Tecnico/
        ├── painel_tecnico.ps1
        ├── stress_test_60s.ps1
        ├── Menu_Hirens_WinPE.bat
        ├── 01_Pos_Formatacao/
        ├── 02_Diagnostico_Hardware/
        ├── 03_Bancada_Stress/
        ├── 04_Limpeza_Reparo/
        └── 05_Antigravity/
```

## Licença
Distribuído sob a licença **MIT**. As ferramentas de terceiros (Ventoy, Hiren's BootCD PE, MemTest86+, Rescuezilla, GParted, Linux Mint, SDIO, Sysinternals, etc.) são baixadas diretamente de suas fontes oficiais e seguem suas respectivas licenças.
