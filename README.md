# MobileGrassField (Unity URP + C#)

Projeto base minimalista para jogo mobile 3D focado em **baixo custo de GPU/CPU**, pronto para ir sendo incrementado ao longo do tempo.

## O que já está implementado

- **Planície estilizada leve** ([`MobileStylizedPlain.shader`](Assets/Shaders/MobileStylizedPlain.shader)):
  - Shader HLSL compatível com **SRP Batcher** e precisão `half` para GPUs mobile.
  - Variação orgânica de cor procedural (sem custo de múltiplas texturas pesadas).
  - Recebe 1 luz direcional suave e neblina de horizonte.
- **Campo de grama em tempo real com vento** ([`MobileStylizedGrass.shader`](Assets/Shaders/MobileStylizedGrass.shader) + [`GrassFieldSpawner.cs`](Assets/Scripts/Environment/GrassFieldSpawner.cs)):
  - Tufos geométricos low-poly (9 triângulos por tufo) **sem alpha-clip/transparência**, evitando *overdraw* em GPUs mobile.
  - Renderização via **GPU Instancing** (`Graphics.RenderMeshInstanced`) dividida em chunks espaciais com *distance* e *frustum culling* e **zero alocações por frame**.
  - Vento calculado no *vertex shader* e leve translucidez nas pontas contra o sol.
- **Iluminação leve**:
  - 1 luz direcional (`SunLight`) + iluminação ambiente `Trilight` + `Fog` linear casando com a cor do céu (sem custo de skybox procedural pesado).
  - URP mobile sem HDR, 1 cascata de sombra e sem passes extras de *Depth/Opaque Texture*.
- **Controle flutuante (Floating Joystick)** ([`FloatingJoystick.cs`](Assets/Scripts/Input/FloatingJoystick.cs)):
  - Aparece exatamente onde você toca na metade esquerda da tela e desaparece ao soltar.
  - Acompanha o dedo suavemente se arrastar além do raio máximo.
  - Área direita opcional ([`TouchLookArea.cs`](Assets/Scripts/Input/TouchLookArea.cs)) para girar a câmera arrastando o dedo.
  - No Unity Editor, também aceita teclado (`WASD` / setas) para testes rápidos.
- **Movimentação modular sem personagem 3D nem animações** ([`PlainExplorerController.cs`](Assets/Scripts/Movement/PlainExplorerController.cs)):
  - Desacoplada via interface [`IMovementInputProvider`](Assets/Scripts/Input/IMovementInputProvider.cs), pronta para receber modelos 3D, física ou sistemas novos sem reescrever o controle.

---

## Como abrir e executar no Unity

1. Abra o **Unity Hub** e clique em **Add > Add project from disk**, selecionando a pasta `MobileGrassField`.
   - Recomendado: **Unity 6 LTS** (`6000.0.x`) ou **Unity 2022.3 LTS** (com URP).
2. Após a importação inicial, no menu superior do Unity clique em:
   `Tools > Mobile Grass Field > Criar Cena Inicial (URP)`
3. Isso criará automaticamente:
   - `Assets/Settings/MobileURP_Asset.asset` e `MobileURP_Renderer.asset`
   - `Assets/Materials/M_StylizedPlain.mat` e `M_StylizedGrass.mat`
   - `Assets/Scenes/MainPlain.unity`
4. Aperte **Play** (no Game View você pode clicar/arrastar com o mouse na metade esquerda para testar o controle flutuante, na metade direita para olhar em volta, ou usar `WASD`).

---

## Compilar Android (APK / AAB) direto no GitHub Actions

O repositório já possui o workflow [`.github/workflows/build-android.yml`](.github/workflows/build-android.yml) e o script [`MobileGrassFieldBuildPipeline.cs`](Assets/Editor/MobileGrassFieldBuildPipeline.cs), que gera a cena inicial URP automaticamente na nuvem e compila o projeto com **IL2CPP + ARM64 + Vulkan/OpenGL ES 3.0**.

### 1. Configurar os Secrets da licença Unity (uma única vez)

No GitHub, acesse **Settings → Secrets and variables → Actions → New repository secret** e cadastre:

- **Licença Personal (gratuita):**
  1. Ative a licença gratuita uma vez no Unity Hub (*Preferences → Licenses → Add → Get a free personal license*) para gerar o arquivo `Unity_lic.ulf`:
     - Windows: `C:\ProgramData\Unity\Unity_lic.ulf`
     - macOS: `/Library/Application Support/Unity/Unity_lic.ulf`
     - Linux: `~/.local/share/unity3d/Unity/Unity_lic.ulf`
  2. Crie os 3 Secrets:
     - `UNITY_LICENSE` — cole todo o conteúdo do arquivo `Unity_lic.ulf`
     - `UNITY_EMAIL` — e-mail da sua conta Unity
     - `UNITY_PASSWORD` — senha da sua conta Unity
- **Licença Pro/Plus:** em vez de `UNITY_LICENSE`, use `UNITY_SERIAL` junto com `UNITY_EMAIL` e `UNITY_PASSWORD`.

### 2. Disparar o build (inclusive pelo celular)

1. Abra a aba **Actions** do repositório no GitHub.
2. Selecione **Build Android (Unity URP)**.
3. Toque em **Run workflow**, escolha `apk` (para instalar direto no celular) ou `aab` (Google Play) e confirme.
4. Ao finalizar, baixe o pacote em **Artifacts → `MobileGrassField-Android-apk`**.

---

## Estrutura pensada para evoluir

```text
.github/
└── workflows/
    └── build-android.yml               # Compila APK/AAB no GitHub Actions (GameCI)
Assets/
├── Editor/
│   ├── MobileGrassFieldBuildPipeline.cs # Build headless Android (IL2CPP/ARM64/Vulkan)
│   └── MobileGrassFieldSceneSetup.cs    # Gera URP, materiais e cena pronta em 1 clique
├── Scripts/
│   ├── Core/
│   │   └── MobilePerformanceBootstrap.cs
│   ├── Environment/
│   │   └── GrassFieldSpawner.cs         # Chunks + GPU Instancing da grama
│   ├── Input/
│   │   ├── IMovementInputProvider.cs    # Interface desacoplada de entrada
│   │   ├── FloatingJoystick.cs          # Controle flutuante touch
│   │   └── TouchLookArea.cs             # Rotação de câmera por toque
│   └── Movement/
│       └── PlainExplorerController.cs   # Movimentação leve sobre a planície
└── Shaders/
    ├── MobileStylizedGrass.shader       # Shader URP de grama com vento (half precision)
    └── MobileStylizedPlain.shader       # Shader URP do terreno da planície
```

### Próximos incrementos sugeridos
- Adicionar terreno com relevo (altura por *heightmap* compartilhada entre o chão, a grama e o controlador).
- Adicionar botões flutuantes de ação (pular, correr, interagir) na camada `MobileHUD`.
- Adicionar interatividade na grama (curvar a grama sob a posição do jogador passando um `Vector4 _PlayerPos` global para `MobileStylizedGrass.shader`).
