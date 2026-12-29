# MobileGrassField (v1.2.0)

Jogo de exploração infinita estilizado em **Godot 4.4.1 (Mobile Renderer)**, otimizado para celulares Android (`arm64-v8a`), com água dinâmica de ondas Gerstner e pesca 3D, cavernas e ravinas com mineração e escavação persistente, bancada de trabalho, fornalha de refinamento, texturas sem emenda, árvores com folhas reais, 8 biomas e geração por seed — compilado automaticamente pelo **GitHub Actions**.

## Novidades da v1.2.0

1. **Água Aprimorada com Ondas Gerstner e Anéis Interativos**
   - 4 ondas direcionais sincronizadas entre o shader (`stylized_water.gdshader`) e a física (`WorldManager.get_water_wave_y`), gerando flutuabilidade real para o jogador nadando e para a boia de pesca.
   - Cáusticas animadas em águas rasas, espuma pulsante nas margens/cristas e anéis circulares interativos ao entrar na água ou fisgar peixes.

2. **Sistema Completo de Pesca 3D (`FishingSystem`)**
   - Equipe o slot `🎣 Pescar` na barra inferior para empunhar a vara de pesca no avatar, arremessar a boia com trajetória parabólica e linha 3D catenária na água.
   - Mini-game mobile de puxar na zona verde ao ouvir/ver a mordida, com peixes específicos de cada bioma, bônus de iscas, vara reforçada e chance de tesouros submersos (ferro, ouro, cristais e relíquias).

3. **Cavernas, Ravinas, Mineração e Escavação Persistente**
   - **Cavernas procedurais** marcadas em ciano no minimapa e na bússola (`CAV`), com rampa de entrada caminhável, pórtico de madeira, tochas acesas, teto rochoso abobadado com estalactites, luz de cristais e veios ricos de **Carvão**, **Ferro**, **Ouro** e **Cristais**.
   - **Ravinas rochosas secas** cortando o terreno com minérios expostos nas paredes e no fundo.
   - **Escavação em tempo real (`⛏ Escavar`):** escave crateras persistentes no solo com reconstrução instantânea dos chunks afetados, descobrindo pedra e veios subterrâneos conforme a profundidade.

4. **Bancada de Trabalho (`CraftingModal`) e Fornalha (`FurnaceModal`)**
   - Presentes prontas para uso em **Vilas** e **Acampamentos da Floresta**, e também construíveis pelo jogador em qualquer lugar (incluindo dentro de cavernas!) pelo sub-menu de `🔨 Construir` junto com **Tochas**, Fogueira, Barraca e Ponte.
   - **Bancada de Trabalho:** fabrique tábuas, tochas de caverna, iscas especiais, provisões e evolua ferramentas (**Picareta de Pedra / Ferro / Ouro & Cristal**, **Pá de Ferro** e **Vara de Pesca Reforçada**).
   - **Fornalha:** produza carvão vegetal, asse peixes (restaura 100% da energia), refine tijolos de pedra, funda barras de ferro e ouro e lapide cristais de caverna com barra de fundição animada.

5. **Mochila Completa e HUD Aprimorado**
   - Barra inferior com 6 slots (`✋ Ação`, `⛏ Escavar`, `🎣 Pescar`, `🔨 Construir`, `🍖 Comer`, `🎒 Bolsa`) + sub-barra retrátil de construção + modal completo de Mochila exibindo todos os 18 recursos e níveis das ferramentas.

## Recursos das Versões Anteriores Mantidos
- 17 texturas procedurais sem emenda com seletor de **Qualidade de Texturas** e **Quantidade de Polígonos** (`Baixa / Média / Alta`) e alcance de até **8 chunks** (`WorkerThreadPool`).
- Árvores 3D com folhas reais recortadas por *alpha scissor*, folhas caindo das copas (`FallingLeavesController`), iluminação do sol padrão travada, menu 3D vivo, mundos salvos, 8 biomas, fauna, NPCs e áudio 100% procedural.

## Download no Celular
Cada push na `main` publica automaticamente o APK release (`arm64-v8a`) na aba **Releases** (`MobileGrassField-v1.2.0.apk`) e como artifact do **GitHub Actions**.
