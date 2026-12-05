# Arcaea VFX SDK

为 Arcaea_std 制作 WebAssembly 演出。全局插件可以在主菜单、选曲、游玩或结算等场景运行，谱面演出则随 AFF 曲包导入。两者共用 ABI 1，可读取触摸、音频频谱和当前场景的数据，用命令控制画面。SDK 提供 C、Zig、Rust 和 AssemblyScript 接口。

## 构建并安装 Prism Echo

**折光回声（Prism Echo）** 在主菜单绘制一枚悬浮的玻璃棱镜。低音点亮棱镜核心，点击背景会激起折射涟漪，插件详情中的 **Light intensity** 可调节亮度。示例用 AssemblyScript 读取帧数据，并通过 GLSL 实现折射和 Bloom。 [示例源码](examples/prism-echo/main.ts) · [着色器](examples/prism-echo/vfx/shaders/) · [清单](examples/prism-echo/vfx/manifest.json)

准备 Node.js、npm 和 CMake，在 SDK 根目录运行以下命令。

```sh
npm install --no-save --no-package-lock assemblyscript@0.27.31
node assemblyscript/build.mjs examples/prism-echo/main.ts --output=examples/prism-echo/vfx/main.wasm
cmake -E chdir examples/prism-echo cmake -E tar cf ../../prism-echo.zip --format=zip vfx
```

在游戏主菜单打开 **Plugins → Import plugin**，选择生成的 `prism-echo.zip`。安装后在 **Details → Enable** 启用，关闭插件面板并返回主菜单即可查看效果。已有的全局插件 ZIP 或 RAR 也从这里导入。

## 打包全局插件与谱面演出

两种包都使用 `vfx/manifest.json`。将 WASM、纹理、音效和着色器放在 `vfx/` 内。在清单和资源加载调用中，包内路径以 `vfx/` 为根目录。

| `scope` | 包结构与导入方式 |
| --- | --- |
| `global` | 将 `vfx/` 打包到归档根目录，通过 **Plugins → Import plugin** 安装。`scenes` 可选 `start`、`main_menu`、`pack_select`、`song_select`、`gameplay`、`results`、`downloads`，省略时适用于全部场景。 |
| `chart` | 将 `vfx/` 放在 AFF 文件所在的曲目目录，随谱面和音频一起打包，通过 **Import Charts** 导入。模块仅在游玩该谱面时运行。 |

`abi` 填 `1`。为每个插件选一个独立的 `id`，可使用小写 ASCII 字母、数字、点、下划线和连字符。`entry` 指向 WASM 文件，省略时使用包内的 `main.wasm`。谱面包可用 `difficultyEntries` 为 `0` 至 `4` 的 AFF 槽位指定入口。以下示例在 `2.aff` 使用 `future.wasm`，其余难度使用 `main.wasm`。

```json
{
  "abi": 1,
  "id": "example.chart-stage",
  "name": "Chart Stage",
  "scope": "chart",
  "entry": "main.wasm",
  "difficultyEntries": { "2": "future.wasm" }
}
```

全局插件按玩家设置的顺序应用，谱面插件最后应用。在谱面清单中设置 `exclusive: true` 可停用该曲目的全局演出和图片替换。

全局包也可以只声明 `assetOverrides` 或 `fontFallbacks`，用于替换图片、音频或配置字体回退。用 `params` 声明 `float`、`bool` 或 `choice` 类型的设置，模块用 `host_read_param` 读取数值，`choice` 的索引从 0 开始。 [Prism Echo 的光强参数](examples/prism-echo/vfx/manifest.json#L10)

## 编译自己的 WASM

演出模块以 freestanding WASM32 为目标，导出 `memory` 和下节所列的 ABI 函数。宿主导入使用 `arcaea` 命名空间。将启动逻辑写入 `mod_init`，让宿主按生命周期调用。

| 语言 | SDK 入口与工具链 |
| --- | --- |
| C | 使用带 WASM 链接器的 Clang。包含 `arcaea_sdk.h` 以使用内存分配器和命令写入器，链接 `runtime.c`。 [C SDK](c/arcaea_sdk.h) · [运行时](c/runtime.c) |
| Zig | 从 `arcaea.zig` 导入 C ABI 和宿主函数。目标设为 `wasm32-freestanding`，并将 `c/` 加入 C 头文件搜索路径。 [Zig 接口](c/arcaea.zig) |
| Rust | 在插件的 `cdylib` crate 中以路径依赖引入 `arcaea-vfx`。运行 `rustup target add wasm32-unknown-unknown`，将随附的 `.cargo/config.toml` 放入插件项目。从该项目运行 `cargo build --release`，将生成的 WASM 放进 `vfx/`。 [Rust SDK](rust/src/lib.rs) · [目标配置](rust/.cargo/config.toml) |
| AssemblyScript | 从 `assemblyscript/assembly/index.ts` 导入 `Frame`、`CommandWriter` 和宿主函数。沿用 Prism Echo 的构建命令，替换入口与输出路径。`build.mjs` 会处理 AssemblyScript 运行时初始化。 [AssemblyScript 接口](assemblyscript/assembly/index.ts) · [构建脚本](assemblyscript/build.mjs) |

如果用 C，从 SDK 根目录编译自己的 `main.c`。将产物写入已准备好的 `vfx/`，再按对应 `scope` 打包。

```sh
clang --target=wasm32-unknown-unknown -std=c11 -O3 -nostdlib -ffreestanding \
  -fno-builtin -mbulk-memory -mno-simd128 -mno-atomics \
  -Wl,--no-entry -Wl,--export-memory -Ic main.c c/runtime.c -o vfx/main.wasm
```

## 生命周期和帧数据

| 导出函数 | 用途 |
| --- | --- |
| `mod_abi_version()` | 返回 ABI 版本 `1`。 |
| `mod_alloc(bytes, align)` | 给宿主分配指定大小和对齐的可写区域，返回非零的线性内存偏移。 |
| `mod_init(config)` | 读取 `ModInitConfig_t`，初始化模块状态，成功时返回 `0`。用 `features` 检查深度纹理、实例化和累计判定等可用能力。 |
| `mod_on_scene(scene, phase)` | 处理 `SCENE_PHASE_ENTER` 和 `SCENE_PHASE_EXIT`，成功时返回 `0`。进场时查找场景节点并创建纹理、着色器、渲染目标等资源。资源句柄属于当前场景，全局 WASM 的内存可跨场景保留。 |
| `mod_seek(chart_time_ms)` | 跳转时按新的谱面毫秒数重建演出状态。宿主会清空旧时间线的命令和后处理历史。 |
| `mod_update(frame, out)` | 读取 `ModFrameInput_t`，把命令区的 `ptr` 和 `bytes` 写入 `out` 指向的 `ModCmdSlice_t`。返回后宿主从该命令区读取数据。 |

ABI 使用小端数字、UTF-8 字符串和列主序矩阵，地址均为 WASM32 线性内存偏移。`ModFrameInput_t` 共 2976 字节，包含视口、设计尺寸、触摸、RMS 和 256 个频谱值。读取场景专属数据前先判断 `scene_id`。游玩数据包括谱面毫秒数、节拍进度和最多 64 条命中事件。读累计判定前检查 `MOD_FEATURE_JUDGMENT_COUNTS`。 [数据布局与函数签名](c/arcaea_mod_abi.h)

命令按提交顺序执行。每条命令以 8 字节的 `ModCmdHeader_t` 开头，`flags` 填 `0`，`payload_bytes` 填补齐到 4 字节后的负载长度。本帧没有命令时将 `ModCmdSlice_t.bytes` 设为 `0`。C、Rust 和 AssemblyScript 提供可跨帧复用的命令写入器。Zig 可用 `finish` 提交自行管理的缓冲区。 [C 写入器](c/arcaea_sdk.h) · [Rust 写入器](rust/src/writer.rs) · [AssemblyScript 写入器](assemblyscript/assembly/index.ts) · [Zig 接口](c/arcaea.zig)

## 绘制、音符和后处理

绘制可选择背景 `LAYER_BG`、游玩区域 `LAYER_PLAYFIELD`、特效前景 `LAYER_VFX_FG` 和 `LAYER_HUD`。用 `host_find_object` 获取公开场景节点，也可以用 `host_create_node` 创建自己的精灵、文字或网格。 [节点和命令定义](c/arcaea_mod_abi.h)

| 功能 | 相关接口 |
| --- | --- |
| 节点与镜头 | `CMD_MAT4_BATCH` 设置节点变换，`CMD_COLOR_VIS_BATCH` 批量设置颜色、显隐与混合模式，`CMD_CAMERA_POSE` 设置镜头位姿。 |
| 网格与粒子 | `CMD_MESH_UPLOAD` 上传网格数据，`CMD_MESH_INSTANCES` 提交实例矩阵与颜色，`CMD_PARTICLE_BATCH` 提交粒子。 |
| 音符与 TimingGroup | `host_read_notes` 和 `host_read_timings` 读取谱面，`host_override_paths` 提交视觉路径。`CMD_NOTE_OVERRIDE_BATCH` 和 `CMD_NOTE_MESH_BIND` 修改音符外观，`CMD_GROUP_POLICY_BATCH` 控制分组的显隐、旋转与滚动等表现。 |
| 着色器与材质 | `host_create_shader` 接收 GLSL 源码，也可用 `MOD_SHADER_ASSET_PATHS` 加载包内文件。`host_uniform_slot` 查找参数槽，`CMD_NODE_SHADER_BIND` 绑定材质，`CMD_UNIFORM_F4_BATCH` 或 `CMD_NODE_UNIFORM_F4` 更新 `vec4` 参数。 |
| 音效 | `host_load_sfx` 加载包内声音，`CMD_PLAY_SFX` 使用句柄、音量与音高触发播放。 |

`host_create_rt` 按视口比例创建离屏目标，Q16 的 `65536` 表示原尺寸，`32768` 表示半尺寸。`CMD_RENDER_GRAPH` 的负载以 `uint32_t` 的 Pass 数量开头，后接 `VfxPostPass` 数组。`src_rt` 为 `0` 时读取 `src_layer` 指定的层，`dst_rt` 为 `0` 时将结果合回该层。 [Prism Echo 的合成流程](examples/prism-echo/main.ts#L96)

GLSL 可通过 `u_srcTex` 读取输入，通过 `u_prevTex` 读取历史。客户端声明 `MOD_FEATURE_DEPTH_TEXTURE` 时，游玩层的 Pass 可启用 `MOD_POST_DEPTH` 并采样 `u_depthTex`。额外相机的深度通过 `u_overlayDepthTex` 提供。 [后处理结构](c/arcaea_mod_abi.h)

HUD 后处理要求清单设置 `allowHudPost: true` 且玩家选择 **Full**。**Reduced Motion** 会限制镜头变化并关闭 HUD 后处理，插件可以读取 `MOD_FLAG_REDUCED_MOTION` 减少自身动画。**Off** 会停用动态演出。

## Native Node Contract & Rendering Conventions

进入 `Gameplay` 时，用 `find(name)`（`host_find_object`）获取这些节点的句柄。容器可整体变换或隐藏，`BindShader` 作用于节点自身的绘制器。

| 节点 | 类型 | `BindShader` | 用途 |
| --- | --- | --- | --- |
| `camera` | `Camera`（`Node`） | 无 | 用 `CMD_CAMERA_POSE` 控制游玩镜头。 |
| `track`、`background` | `Sprite` | 支持 | 轨道底图和背景图。 |
| `videoBackground` | `Node` | 无 | 视频背景容器。 |
| `hud`、`infoPanel`、`hpBar` | `Node` | 无 | 左侧 HUD、曲目信息和回忆率条各自的容器。 |
| `skyInputLine` | `Node` | 无 | 天空输入线与其图标的共同父节点。 |
| `skyInputSprite`、`skyInputLabel` | `Sprite` | 支持 | 天空输入线的图像和标签图像，可分别绑定着色器。 |
| `frIndicator`、`pmIndicator` | `Sprite` | 支持 | 独立的 Full Recall 和 Pure Memory 指示图标。 |
| `beatLines` | `Node` | 无 | 游玩区域的节拍线容器。 |
| `track.divide12`、`track.divide23`、`track.divide34` | `Sprite` | 支持 | 标准 4K 的三条分隔线，按相邻车道编号。`divide01` 和 `divide45` 是外侧分隔线。 |
| `track.critical1` 至 `track.critical4` | `Sprite` | 支持 | 标准 4K 的四条判定线，从左到右。`critical0` 和 `critical5` 属于外侧车道。 |
| `track.extraLeft`、`track.extraRight`、`track.edgeExtraLeft`、`track.edgeExtraRight` | `Sprite` | 支持 | 两侧扩展车道及轨道边缘。 |
| `combo`、`score` | `Label` | 受限 | 使用 Cocos 的字体和字形绘制管线。 |
| `title`、`composer`、`difficultyText` | `ui::Text`（`Label` 绘制器） | 受限 | 曲名、作者和难度文字。 |
| `jacket`、`pause` | UI 控件（`Sprite` 绘制器） | 支持 | 绑定封面或暂停按钮当前状态的绘制器。 |

隐藏原生 HUD 时应同时将独立的 `combo` 设为 `visible=false`。连击归零时，原生逻辑隐藏标签并保留旧文本。自行控制显隐时只在 `Frame.combo(frame) > 0` 时显示，避免零连击时出现旧数字。

原生精灵通常使用预乘 alpha，默认沿用精灵自身的混合约定。若片元着色器输出直通 alpha，在 `bindShader(handle, shader, tex0, tex1, TextureFlag.StraightAlpha)` 中指定该标志以选择相应的混合因子。绑定标志控制输出混合，纹理采样和 `v_tint` 仍遵循原生精灵的预乘约定。需要读取直通 alpha 纹理时，在 `loadTexture` 中指定 `TextureFlag.StraightAlpha`。

`CMD_CAMERA_POSE` 的 `near_p` 和 `far_p` 可各自设为 `0`，以保留对应的原生裁剪面。主游玩镜头的原生值为 `1.0` 和 `10000.0`，ArcTap 镜头的原生远裁剪面为 `9000.0`。

`MOD_NODE_TEXT` 的布局框以左下角为局部原点。用 `CMD_MAT4_BATCH` 放置文字时，平移量指定布局框左下角，水平和垂直对齐只改变字形在框内的位置。

Cocos 在批处理时变换精灵顶点，因此精灵模板使用 `CC_PMatrix`。2D 模板传出 `v_screen`，透视游玩区域模板传出 `v_clip`，供片元着色器插值后做透视除法。 [2D 精灵模板](templates/sprite_2d.vert) · [3D 游玩区域模板](templates/playfield_3d.vert)

AssemblyScript 提供 `createSpriteNode`、`createMeshNode`、`createTextNode`，以及 `CommandWriter.bindShader`、`nodeUniform`、`nodeOrder` 和 `textLayout`。文字对齐可用 `TextAlignH` 和 `TextAlignV`。`CommandWriter.camera` 读取列主序基底，`cameraEuler` 接收弧度并直接写入 `Ry * Rx * Rz`。`Frame` 提供有类型的游玩字段、累计判定和命中记录读取方法。 [AssemblyScript 接口](assemblyscript/assembly/index.ts)

## 开发与热重载

Linux 和 Windows 客户端用 `--vfx-dev` 启动，可查看帧诊断，并热重载已安装或预览模块的 WASM 和通过 `MOD_SHADER_ASSET_PATHS` 加载的着色器。AssemblyScript 构建命令可加 `--watch`，脚本会在编译成功后替换输出文件。调试已安装的插件时，把输出指向游戏当前加载的模块文件。

`host_read_asset` 可用容量 `0` 查询包内文件大小，再分配缓冲读取内容。检查 `MOD_FEATURE_ASSET_READ_ERRORS` 后可按 `ModAssetReadError_e` 处理文件缺失、容量不足、读取失败或文件过大。模块可用 `host_log` 输出诊断。 [宿主接口](c/arcaea_mod_abi.h)

## 谱面格式转换

全局插件可声明 `chartImporter`。启用后，游戏从 **Import Charts** 解包时选取匹配扩展名的转换器。将编译好的 `importer.wasm` 放入 `vfx/`，在清单的 `extensions` 中使用带点的小写后缀。

```json
{
  "abi": 1,
  "id": "example.chart-importer",
  "scope": "global",
  "chartImporter": {
    "entry": "importer.wasm",
    "extensions": [".mychart"]
  }
}
```

转换模块导出 `mod_abi_version()` 和 `mod_convert()`，转换成功时 `mod_convert()` 返回 `0`。在 `mod_convert` 中调用 `host_read_asset` 读取输入归档，空路径返回以 NUL 分隔的文件名。用 `host_import_write` 写出新文件，或用 `host_import_copy` 从原归档或插件 `vfx/` 复制资源。产物可包含 AFF、音频、`songlist` 和谱面 `vfx/`，客户端将其交回原生曲包导入流程。 [转换接口](c/arcaea_mod_abi.h)

## 从游戏工程导出 SDK

直接使用游戏工程中的 SDK 时，在 `work_space/sdk/` 运行上面的示例构建命令。要生成可独立分发的 SDK，从游戏工程根目录使用已配置的 Linux CMake 构建目录。

```sh
cmake --build work_space/build/desktop --target arcaea_vfx_sdk
```

输出 `work_space/build/desktop/vfx-examples/arcaea-vfx-sdk.zip`，其中包含各语言接口、本文、着色器模板和 Prism Echo 源码。
