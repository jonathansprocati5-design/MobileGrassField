# MobileGrassField (Godot 4 — Mobile Renderer)

Projeto base minimalista para jogo mobile 3D em **Godot 4.4 (Mobile Renderer)**, focado em **baixo custo de GPU/CPU**, pronto para ir incrementando ao longo do tempo e com **compilação automática de APK direto no GitHub Actions** (sem precisar de licença nem PC).

## O que está implementado

- **Planície estilizada leve** ([`stylized_plain.gdshader`](shaders/stylized_plain.gdshader)):
  - Shader leve sem PBR especular pesado (`diffuse_lambert, specular_disabled`).
  - Variação orgânica procedural de tons de grama (sem custo de múltiplas texturas).
- **Campo de grama com vento e GPU Instancing** ([`stylized_grass.gdshader`](shaders/stylized_grass.gdshader) + [`grass_field_spawner.gd`](scripts/environment/grass_field_spawner.gd)):
  - Tufos geométricos *low-poly* (3 lâminas / 9 triângulos por tufo), **sem transparência/*alpha-clip*** (evita *overdraw* em GPUs mobile).
  - Dividido em *chunks* de `MultiMeshInstance3D` com `visibility_range_end` e *frustum culling* executados nativamente em C++ (custo zero de script por frame).
  - Vento ondulando em espaço de mundo no *vertex shader* e leve translucidez contra o sol (`BACKLIGHT`).
- **Iluminação leve** ([`main_plain.tscn`](scenes/main_plain.tscn)):
  - 1 `DirectionalLight3D` com sombra ortogonal simples (`1024px`, 1 cascata) + céu procedural leve + `Fog` suave no horizonte (sem SDFGI, SSR ou pós-processamento pesado).
- **Controle flutuante multitouch** ([`floating_joystick.gd`](scripts/input/floating_joystick.gd) + [`touch_look_area.gd`](scripts/input/touch_look_area.gd)):
  - O joystick surge exatamente onde você toca na metade esquerda da tela, acompanha o dedo se passar do raio e some suavemente ao soltar.
  - A metade direita permite girar a câmera arrastando o dedo de forma independente (multitouch real).
  - No PC/Editor, também aceita mouse e `WASD`/setas.
- **Movimentação modular sem personagem 3D nem animações** ([`plain_explorer.gd`](scripts/movement/plain_explorer.gd)):
  - Base limpa pronta para adicionar relevo, física ou modelos 3D depois.

---

## Como baixar o APK compilado pelo celular

A cada push na branch `main` (ou clicando manualmente em **Run workflow**), o workflow [`.github/workflows/build-android.yml`](.github/workflows/build-android.yml) gera o APK automaticamente:

1. Abra a aba **Actions** do repositório no GitHub.
2. Abra a execução mais recente de **Build Android APK (Godot 4)**.
3. Role até **Artifacts** e baixe **`MobileGrassField-Android-APK`**.
4. Extraia o `.zip` no celular e instale o `MobileGrassField.apk`.

---

## Estrutura do projeto

```text
.github/
└── workflows/
    └── build-android.yml                 # Gera APK Android no GitHub (sem licença/secrets)
scenes/
└── main_plain.tscn                       # Cena principal (planície, luz, câmera e HUD)
scripts/
├── environment/
│   └── grass_field_spawner.gd            # Chunks MultiMeshInstance3D (GPU Instancing)
├── input/
│   ├── floating_joystick.gd              # Controle flutuante multitouch
│   └── touch_look_area.gd                # Giro de câmera multitouch
├── movement/
│   └── plain_explorer.gd                 # Movimentação suave pela planície
└── ui/
    └── hud_hint_fade.gd                  # Dica inicial que some após o primeiro toque
shaders/
├── stylized_grass.gdshader               # Shader de grama com vento e translucidez
└── stylized_plain.gdshader               # Shader leve do chão da planície
export_presets.cfg                        # Preset Android (APK arm64-v8a + armeabi-v7a)
project.godot                             # Configuração Godot 4.4 (Mobile Renderer)
```
