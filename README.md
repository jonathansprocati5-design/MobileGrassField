# MobileGrassField (v1.1.0)

Jogo de exploração infinita estilizado em **Godot 4.4.1 (Mobile Renderer)**, otimizado para celulares Android (`arm64-v8a`), com texturas procedurais sem emenda, árvores com folhas reais, folhas caindo, animações fluidas, geração por seed, 8 biomas, estruturas, ciclo dia/noite natural e construção modular — compilado automaticamente pelo **GitHub Actions**.

## Novidades da v1.1.0

1. **15 Texturas Sem Emenda (`assets/textures/` + `TextureLibrary`)**
   - **Terreno:** grama, areia, rocha e neve misturados por bioma/altura/inclinação no [stylized_plain.gdshader](shaders/stylized_plain.gdshader).
   - **Árvores e folhagem:** casca, cachos de folhas largas, ramos de pinheiro, folhas de palmeira, folha caindo e lâmina de grama.
   - **Estruturas, avatar e água:** tábuas de madeira, blocos de pedra, telhas escamadas, tecido/pelagem e *normal map* animado para água.
   - Resolução ajustável em tempo real nas opções gráficas (**Baixa 64px / Média 128px / Alta 256px**).

2. **Árvores 3D com Folhas Reais (Zero Esferas / Zero Cones!)**
   - Carvalho, pinheiro, acácia, bétula/cerejeira e palmeira reconstruídos com troncos/galhos orgânicos e cartões de folhas recortadas por *alpha scissor* (`ALPHA_SCISSOR_THRESHOLD`), incluindo movimento de tremor fino das folhas ao vento.
   - Arbustos também refeitos com cartões de folhas reais em shader dedicado (`stylized_flora.gdshader`).

3. **Folhas Caindo das Árvores**
   - `FallingLeavesController` em 1 único `MultiMesh` draw call: folhas nascem nas copas reais das árvores próximas, herdam a cor da folhagem (rosa na Cerejeira, verde no Carvalho, oliva na Savana, agulhas na Taiga), giram e balançam com o vento e pousam brevemente no solo.

4. **Animações e Modelos Aprimorados**
   - **Explorador 3D:** geometria arredondada (cápsulas/cilindros nos tiers Média/Alta), textura de tecido/couro/metal, cachecol articulado esvoaçante, respiração no `idle`, *squash-and-stretch* ao pular/pousar e golpe em 2 tempos.
   - **Fauna & NPCs:** pelagem/roupas texturizadas, giros suaves com `lerp_angle`, cabeça pastando/olhando, cauda abanando, arco de salto do coelho, cauda ondulante nos peixes, inclinação das asas nos pássaros e aceno dos aldeões.

5. **Alcance Máximo de Chunks Aumentado + Configurações Refinadas**
   - Alcance máximo aumentado de **5 para 8 chunks** (`WorkerThreadPool` com 3 tasks paralelas e até 2 chunks aplicados/frame quando há fila).
   - **Iluminação do sol, sombras, raios solares e ciclo dia/noite travados no padrão calibrado** (removidos das configurações).
   - Adicionados na aba **Gráficos**: **Qualidade de Texturas** (`Baixa / Média / Alta`) e **Quantidade de Polígonos** (`Baixa / Média / Alta`), alterando terreno, água, árvores, grama, pedras, flora, folhas caindo e avatar em tempo real.

## Recursos da Base v1.0.0 Mantidos
- Menu principal 3D vivo, mundos salvos e persistência (`user://settings.cfg` e `user://worlds/`).
- HUD mobile com bússola, minimapa, diário de exploração, hotbar, modo foto, *safe-area* e modo canhoto.
- 8 biomas (Planície, Floresta, Savana, Deserto, Taiga, Montanhas Nevadas, Bosque de Cerejeiras, Pântano), vilas com moinho, acampamentos, ruínas, santuários, relíquias, pontes sobre rios e áudio 100% procedural.

## Download no Celular
Cada push na `main` publica automaticamente o APK release (`arm64-v8a`) na aba **Releases** (`MobileGrassField-v1.1.0.apk`) e como artifact do **GitHub Actions**.
