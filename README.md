# MobileGrassField (Godot 4 — Mobile Renderer)

Projeto base leve para jogo mobile 3D em **Godot 4.4 (Mobile Renderer)**, agora com **geração procedural infinita por Seed (estilo Minecraft)**, **6 biomas**, **árvores low-poly instanciadas**, **lagos e rios automáticos** e **compilação automática de APK direto no GitHub Actions**.

## Novidades da v0.4.0

- **Geração por Seed estilo Minecraft (`WorldGenerator`)**:
  - Aceita números (`42819`, `-12345`) ou texto livre (`brasil`, `floresta`), com botão **`🎲 Aleatória`** direto no menu `⚙ Config`.
  - Mesmo mundo 100% reproduzível a partir da mesma seed usando `FastNoiseLite` (C++) e RNG determinístico por chunk.
- **Mundo infinito em chunks (`WorldManager` + `WorldChunk`)**:
  - Streaming contínuo de chunks `24×24m` (constrói no máximo 1 chunk/frame durante a exploração para evitar travadas).
  - *Frustum culling* explícito (6 planos da câmera) + LOD de grama por distância + água criada sob demanda apenas onde há lagos/rios.
  - Navegação infinita: atravessa rios/lagos nadando suavemente e desvia dos troncos das árvores sem `StaticBody3D` pesado.
- **6 Biomas com transição contínua**:
  - **Planície**, **Floresta**, **Savana**, **Deserto**, **Taiga** e **Montanhas Nevadas** (neve alpina acima de `9.5m` e rocha em encostas íngremes).
- **Árvores e vegetação low-poly via GPU Instancing (`WorldMeshes` + `stylized_tree.gdshader`)**:
  - Carvalhos, acácias de savana (copas achatadas), pinheiros (com neve em altitude/neve), cactos do deserto e pedras coloridas por bioma.
  - Vento compartilhado nas copas das árvores e na grama (com interação ao caminhar).
- **HUD e Configurações Mobile (`SettingsMenu`)**:
  - Selo superior esquerdo mostra `FPS`, escala 3D, `Chunks visíveis/carregados`, bioma atual, coordenadas `X/Z` e `Seed` ativa.
  - Controles de **Mundo & Seed**, **Alcance de Chunks (2–5)**, **Renderização Real**, **Física da Grama/Árvores** e **Raios de Sol**.

---

## Como baixar o APK compilado pelo celular

1. Abra a aba **Actions** do repositório no GitHub.
2. Abra a execução mais recente de **Build Android APK (Godot 4)**.
3. Role até **Artifacts** e baixe **`MobileGrassField-Android-APK`**.
4. Extraia o `.zip` no celular e instale o `MobileGrassField.apk`.

---

## Estrutura principal

```text
scripts/
├── world/
│   ├── world_generator.gd    # Seed estilo Minecraft, Multi-Noise, 6 biomas, rios e árvores
│   ├── world_meshes.gd       # Malhas low-poly compartilhadas (grama, carvalho, pinheiro, cacto, pedra)
│   ├── world_chunk.gd        # Construtor de chunk (terreno, água, grama, árvores, colisores)
│   └── world_manager.gd      # Streaming infinito, frustum culling, LOD e física
├── movement/
│   └── plain_explorer.gd     # Exploração infinita, natação leve e colisão com troncos
├── input/                    # Controle flutuante multitouch e área de câmera
├── effects/                  # Raios de sol (God Rays)
└── ui/                       # Menu de configurações (Seed, Render, Física, Raios)
shaders/
├── stylized_plain.gdshader   # Terreno com cores contínuas de biomas (vertex color)
├── stylized_grass.gdshader   # Grama por bioma com vento e interação
├── stylized_tree.gdshader    # Árvores com tronco/copa separados, vento e neve
├── stylized_water.gdshader   # Água infinita por profundidade de chunk (UV.x)
├── stylized_sky.gdshader     # Céu atmosférico leve com nuvens e sol
└── sun_rays.gdshader         # Raios de sol mobile (8 amostras com discard)
```
