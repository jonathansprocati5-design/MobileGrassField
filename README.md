# MobileGrassField (v1.0.0)

Jogo de exploração infinita estilizado em **Godot 4.4.1 (Mobile Renderer)**, otimizado para celulares Android (`arm64-v8a`), com geração procedural de mundos por seed, estruturas, ciclo dia/noite, clima dinâmico, fauna, personagem 3D e construção modular — tudo **100% procedural** (sem assets pesados externos) e compilado automaticamente pelo **GitHub Actions**.

## Principais Recursos (v1.0.0)

1. **Menu Principal, Mundos Salvos & Persistência**
   - Cenário 3D ao vivo orbitado pela câmera.
   - Botões **Continuar**, **Novo Mundo** (nome + seed + visual do personagem), **Mundos Salvos** (jogar/excluir) e **Configurações**.
   - Salvamento automático de configurações (`user://settings.cfg`) e progresso do mundo (`user://worlds/`: seed, posição, horário, inventário, construções, recursos coletados, descobertas e distância).
   - Auto-save periódico (30s) e ao minimizar o app Android (`NOTIFICATION_APPLICATION_PAUSED`).

2. **HUD Mobile Completo & Modo Foto**
   - Suporte a *safe-area* (notch/câmera frontal), botão **Voltar** do Android (Pausa) e **Modo Canhoto**.
   - **Bússola** superior com cardeais, relógio e marcador da estrutura mais próxima.
   - **Minimapa** leve (48×48 atualizado a cada ~4,5m) com biomas, água e estruturas.
   - **Diário de Exploração** (biomas, estruturas, relíquias, distância e receitas).
   - **Hotbar** com 5 slots touch (`Coletar`, `Fogueira`, `Barraca`, `Ponte`, `Fruta`).
   - Botão de **Modo Foto** (`👁`) para ocultar o HUD.

3. **Personagem 3D & Câmera 1ª/3ª Pessoa**
   - Avatar low-poly articulado com **6 paletas de roupa** e **4 estilos de chapéu**.
   - Câmera alternável entre 1ª pessoa (com *head-bob*) e 3ª pessoa protegida contra atravessar o terreno.
   - Física completa: gravidade, pulo com *coyote time*, corrida com stamina, natação, limite de inclinação, colisão com árvores/pedras/estruturas, pontes caminháveis e partículas nos pés (água/areia/neve).

4. **Mundo Infinito (8 Biomas), Estruturas & Flora**
   - Seed determinística estilo Minecraft com `FastNoiseLite`.
   - **8 biomas:** Planície, Floresta, Savana, Deserto, Taiga, Montanhas Nevadas, Bosque de Cerejeiras e Pântano.
   - **6 árvores dedicadas:** carvalho, pinheiro, cacto, acácia, palmeira costeira e bétula/cerejeira + LOD distante (`tree_lod_mesh`).
   - **Flora secundária:** flores coloridas, arbustos de frutas, cogumelos e vitórias-régias.
   - **Estruturas/POIs niveladas:** Vilas com moinho giratório e casas iluminadas à noite, Acampamento da Floresta, Posto da Savana, Ruínas do Deserto, Chalé da Taiga, Santuário Nevado, Cabana do Pântano e **pontes de madeira sobre rios**.

5. **Ciclo Dia/Noite, Clima, Fauna & Áudio Procedural**
   - Sol/lua dinâmicos, estrelas cintilantes à noite, sincronia de luz/neblina/água/grama/raios de sol e luzes noturnas nas vilas.
   - Clima adaptado ao bioma: **chuva**, **neve** e **poeira** com nuvens escuras e vento variável.
   - Animais por bioma (ovelha, coelho, veado, camelo, raposa), peixes, pássaros em bando, borboletas/vagalumes e **NPCs moradores** que indicam a direção de estruturas reais.
   - **AudioManager 100% procedural:** passos por superfície, ações (cortar, minerar, construir, coletar, pular), ambiências por bioma e música suave.

6. **Performance Mobile & Arquitetura**
   - Cache de grade de altura/clima por chunk + **WorkerThreadPool** assíncrono (elimina engasgos ao explorar).
   - **Floating Origin** automático ao passar de ±1.600m.
   - Sombra assada barata na grama sob a copa das árvores, frustum culling, desligamento de sombras distantes e **DRS (Escala Dinâmica de Resolução)**.
   - Ícones adaptativos PNG, boot splash e APK **Release** apenas `arm64-v8a`.

## Download no Celular

Cada push na `main` gera automaticamente o APK release na aba **Releases** (`MobileGrassField-v1.0.0.apk`) e como artifact do **GitHub Actions**.

### Keystore persistente (opcional)
Sem secrets, o workflow gera uma keystore de release automaticamente para compilar sem configuração. Se quiser manter a mesma assinatura entre atualizações (para preservar saves ao atualizar o APK sem desinstalar), adicione os Secrets no repositório:
- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_ALIAS`
- `ANDROID_KEYSTORE_PASS`
