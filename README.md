# MobileGrassField (Godot 4 — Mobile Renderer)

Projeto base leve para jogo mobile 3D em **Godot 4.4 (Mobile Renderer)**, focado em **gráficos bonitos com baixo custo de GPU/CPU** e **compilação automática de APK direto no GitHub Actions** (sem precisar de licença nem PC).

## O que está implementado (v0.2.0)

- **Alta densidade de grama + física interativa** ([`stylized_grass.gdshader`](shaders/stylized_grass.gdshader) + [`grass_field_spawner.gd`](scripts/environment/grass_field_spawner.gd)):
  - Mais de **20.000 tufos** (~60.000+ lâminas) em *chunks* de `MultiMeshInstance3D` (GPU Instancing) que acompanham o relevo e contornam naturalmente a margem do lago.
  - Física de vento com rajadas e **interação física real** (a grama se abre/curva onde você caminha).
- **Lago orgânico com água estilizada** ([`plain_terrain.gd`](scripts/environment/plain_terrain.gd) + [`stylized_water.gdshader`](shaders/stylized_water.gdshader) + [`stylized_plain.gdshader`](shaders/stylized_plain.gdshader)):
  - Bacia orgânica com margem de areia úmida, gradiente de profundidade turquesa → azul profundo, ondulações animadas, reflexo Fresnel do céu, espuma na margem e pedras *low-poly*.
- **Céu atmosférico, sol aprimorado e nuvens** ([`stylized_sky.gdshader`](shaders/stylized_sky.gdshader)):
  - Sol dourado suave com núcleo luminoso, corona e espalhamento atmosférico (*Mie glow*), acompanhado de nuvens em camadas com auto-sombreamento e bordas douradas perto do sol.
- **Raios de sol interativos com o cenário** ([`sun_rays.gdshader`](shaders/sun_rays.gdshader) + [`sun_rays_controller.gd`](scripts/effects/sun_rays_controller.gd)):
  - Feixes crepusculares (*God Rays*) que reagem em tempo real à posição da câmera, às nuvens, colinas, pedras e grama, totalmente ajustáveis no menu.
- **Menu de Configurações no jogo** ([`settings_menu.gd`](scripts/ui/settings_menu.gd)):
  - **Renderização Real do Jogo:** escala de resolução 3D (50%–125%), limite de FPS (30/60/Ilimitado), MSAA 3D, sombras, densidade e distância da grama + medidor de FPS em tempo real.
  - **Simulação de Física da Grama:** modo (Estática / Vento Leve / Completa + Interação), taxa de atualização em Hz (Fluida / 60 / 30 / 15 Hz), força/velocidade do vento e força de interação.
  - **Raios de Sol:** ligar/desligar, intensidade, comprimento, abertura, densidade e tonalidade.
- **Controle flutuante multitouch (sem personagem 3D nem animações)** ([`floating_joystick.gd`](scripts/input/floating_joystick.gd) + [`touch_look_area.gd`](scripts/input/touch_look_area.gd) + [`plain_explorer.gd`](scripts/movement/plain_explorer.gd)).

---

## Como baixar o APK compilado pelo celular

1. Abra a aba **Actions** do repositório no GitHub.
2. Abra a execução mais recente de **Build Android APK (Godot 4)**.
3. Role até **Artifacts** e baixe **`MobileGrassField-Android-APK`**.
4. Extraia o `.zip` no celular e instale o `MobileGrassField.apk`.
