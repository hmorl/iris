package iris

import "core:os/os2"
import "core:path/filepath"
//       ⌒      
//  ┬ ┬─┐ ┬ ┌─┐ 
//  │ ├┬┘ │ └─┐ 
//  ┴ ┴└─ ┴ └─┘ 

import "core:c/libc"
import "core:fmt"
import "core:log"
import "core:math"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:time"
import rl "vendor:raylib"

// WINDOW_WIDTH :: 720
// WINDOW_HEIGHT :: 576
WINDOW_WIDTH :: 960
WINDOW_HEIGHT :: 540

TARGET_FPS :: 60

Quit_Action :: enum {
	none,
	quit,
	request_reboot_composite_pal,
	request_reboot_composite_ntsc,
	request_reboot_hdmi,
}

Mode :: enum {
	Global_Scene,
	Global_Fx,
	Scene,
}

State :: struct {
	audio_level:      f32,
	show_fps:         bool,
	enable_warp:      bool,
	enable_grayscale: bool,
	enable_pixelate:  bool,
	enable_bloom:     bool,
	enable_sphere:    bool,
	enable_cursor:    bool,
	should_exit:      bool,
	quit_action:      Quit_Action,
	should_quit:      bool,
	is_first_frame:   bool,
	scene_param_1:    Scene_Param,
	scene_param_2:    Scene_Param,
	scene_param_3:    Scene_Param,
	vis_params:       Params,
}

create_docs_dir :: proc() -> string {
	docs_dir, err := os2.user_documents_dir(context.temp_allocator)
	if (err != nil) {
		log.warn("Failed to get user documents directory: ", err)
		return ""
	}

	iris_docs_dir: string
	iris_docs_dir, err = os2.join_path([]string{docs_dir, "iris"}, context.allocator)
	if (err != nil) {
		log.warn("Failed to create iris docs path: ", err)
		return ""
	}

	if (os2.exists(iris_docs_dir)) {
		return iris_docs_dir
	}

	log.info("Creating iris directory at: ", iris_docs_dir)
	if (os2.make_directory(iris_docs_dir) != nil) {
		log.warn("Failed to create iris directory: ", err)
		return ""
	}

	return iris_docs_dir
}

update_global_fx_uniforms :: proc(shader: rl.Shader, st: ^State) {
	set_shader_uniform(shader, "u_pixelateAmount", 16)
	set_shader_uniform(shader, "u_enablePixelate", st.enable_pixelate)
	set_shader_uniform(shader, "u_enableWarp", st.enable_warp)
	set_shader_uniform(shader, "u_enableGrayscale", st.enable_grayscale)
	set_shader_uniform(shader, "u_enableBloom", st.enable_bloom)
	set_shader_uniform(shader, "u_enableSphere", st.enable_sphere)
	set_shader_uniform(shader, "u_time", cast(f32)rl.GetTime() * 1.0)

	set_shader_uniform(
		shader,
		"u_resolution",
		rl.Vector2{st.vis_params.width_f, st.vis_params.height_f},
	)
	warp_pos: rl.Vector2 = {
		f32(lfo(0.3, .rand, 0.0, {}, 123, 0.7)),
		f32(lfo(0.2, .rand, 0.0, {}, 97, 0.7)),
	}
	set_shader_uniform(shader, "u_warpPos", warp_pos)
}

main :: proc() {
	context.logger = log.create_console_logger(log.Level.Info, log.Options{.Level})

	rl.SetTraceLogLevel(rl.TraceLogLevel.WARNING)
	rl.SetConfigFlags({.VSYNC_HINT, .WINDOW_RESIZABLE})
	rl.SetTargetFPS(TARGET_FPS)

	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "⌒")
	defer rl.CloseWindow()

	rl.SetExitKey(rl.KeyboardKey.KEY_NULL)

	key_mapper: Key_Mapper
	key_mapper_initialize(&key_mapper)
	key_mapper_latch_layer(&key_mapper, .Scene_Mode)

	audio_ctx: Audio_Context

	device_name_filter := ""
	if (len(os.args) > 1) {
		device_name_filter = strings.trim_prefix(os.args[1], "--device-filter=")
	}

	if (init_audio(&audio_ctx, device_name_filter) != true) {
		log.fatal("Failed to initialise audio engine")
		os.exit(1)
	}
	defer deinit_audio(&audio_ctx)

	state: State
	state.enable_cursor = true
	state.audio_level = 0.5
	is_first_frame := true

	iris_docs := create_docs_dir()
	init_params(
		&state.vis_params,
		iris_docs,
		rl.GetScreenWidth(),
		rl.GetScreenHeight(),
		BUFFER_SIZE,
	)

	scene_manager: Scene_Manager
	init_scenes(&scene_manager, state.vis_params)
	defer deinit_scenes(&scene_manager)

	scene_texture: rl.RenderTexture2D
	defer rl.UnloadRenderTexture(scene_texture)

	global_fx_shader := iris_load_shader("../shaders/multi_fx.frag")
	defer rl.UnloadShader(global_fx_shader)

	for !(rl.WindowShouldClose() || state.should_exit) {
		defer state.is_first_frame = false

		if (rl.IsWindowResized() || is_first_frame) {
			rl.UnloadRenderTexture(scene_texture)
			scene_texture = rl.LoadRenderTexture(rl.GetScreenWidth(), rl.GetScreenHeight())
		}

		if state.quit_action != .none && rl.IsKeyPressed(rl.KeyboardKey.Y) {
			state.should_exit = true
		} else if state.quit_action != .none && rl.IsKeyPressed(rl.KeyboardKey.N) ||
		   rl.IsKeyPressed(rl.KeyboardKey.ESCAPE) {
			state.quit_action = .none
		}

		state.scene_param_1.is_new = false
		state.scene_param_2.is_new = false
		state.scene_param_3.is_new = false
		trigger := false

		if (state.quit_action == .none) {
			actions := key_mapper_update(&key_mapper)

			for a in actions {
				#partial switch a.type {
				case .app_shut_down:
					state.quit_action = .quit
				case .app_reboot_hdmi:
					state.quit_action = .request_reboot_hdmi
				case .app_reboot_composite_ntsc:
					state.quit_action = .request_reboot_composite_ntsc
				case .app_reboot_composite_pal:
					state.quit_action = .request_reboot_composite_pal
				case .app_toggle_fps:
					state.show_fps = !state.show_fps
				case .app_toggle_cursor:
					{
						state.enable_cursor = !state.enable_cursor
						if (state.enable_cursor) {
							rl.EnableCursor()
						} else {
							rl.DisableCursor()
						}
					}
				case .global_fx_mode_enter:
					key_mapper_latch_layer(&key_mapper, .Global_Fx_Mode)
				case .enter_scene_mode:
					key_mapper_latch_layer(&key_mapper, .Scene_Mode)
				case .global_scene_mode_enter:
					key_mapper_latch_layer(&key_mapper, .Global_Scene_Mode)
				case .fx_toggle_pixelate:
					state.enable_pixelate = !state.enable_pixelate
				case .fx_toggle_warp:
					state.enable_warp = !state.enable_warp
				case .fx_toggle_grayscale:
					state.enable_grayscale = !state.enable_grayscale
				case .fx_toggle_bloom:
					state.enable_bloom = !state.enable_bloom
				case .fx_toggle_sphere:
					state.enable_sphere = !state.enable_sphere
				case .fx_clear:
					state.enable_pixelate = false
					state.enable_warp = false
				case .audio_input_level:
					param := a.param.?
					level := map_val(f32(param.value), 0, f32(param.range - 1), 0.0, 1.0)
					state.audio_level = level
				case .global_scene_switch:
					param := a.param.?
					scene_num := int(param.value)
					if (scene_num < len(scene_manager.scenes)) {
						scene_manager.active_scene = &scene_manager.scenes[scene_num]
					}
				case .scene_set_param_1:
					state.scene_param_1 = Scene_Param{a.param.?, true}
				case .scene_set_param_2:
					state.scene_param_2 = Scene_Param{a.param.?, true}
				case .scene_set_param_3:
					state.scene_param_3 = Scene_Param{a.param.?, true}
				case .trigger:
					trigger = true
				}
			}
		}

		buffer := audio_ctx.data.buffers[audio_ctx.data.read_buffer] * f32(state.audio_level)
		spectrum := calc_spectrum(buffer[:], context.temp_allocator)
		spectrum_a_weighted := calc_a_weighted_spectrum(spectrum, context.temp_allocator)

		update_params(
			&state.vis_params,
			{f32(scene_texture.texture.width), f32(scene_texture.texture.height)},
			buffer[:],
			calc_rms(buffer[:]),
			spectrum_a_weighted,
			calc_centroid(spectrum_a_weighted),
			{state.scene_param_1, state.scene_param_2, state.scene_param_3},
			trigger,
		)

		draw_scene(scene_manager.active_scene, state.vis_params, scene_texture)

		{
			rl.BeginDrawing()
			defer rl.EndDrawing()

			update_global_fx_uniforms(global_fx_shader, &state)

			{
				rl.BeginShaderMode(global_fx_shader)
				defer rl.EndShaderMode()

				rl.ClearBackground(rl.BLACK)
				rl.DrawTexturePro(
					texture = scene_texture.texture,
					source = {
						width = f32(scene_texture.texture.width),
						height = f32(-scene_texture.texture.height),
					},
					dest = {0, 0, f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())},
					origin = {0, 0},
					rotation = 0,
					tint = rl.WHITE,
				)
			}

			// draw_ui_overlay(scene_manager.active_scene)

			if (state.show_fps) {
				draw_label(rl.TextFormat("%d FPS", rl.GetFPS()), {32, 32})
			}

			#partial switch state.quit_action {
			case .quit:
				draw_label("shut down IRIS? [y / n]", state.vis_params.center_f, .Center)
			case .request_reboot_composite_pal:
				draw_label(
					"reboot IRIS - Composite (PAL)? [y / n]",
					state.vis_params.center_f,
					.Center,
				)
			case .request_reboot_composite_ntsc:
				draw_label(
					"reboot IRIS - Composite (NTSC)? [y / n]",
					state.vis_params.center_f,
					.Center,
				)
			case .request_reboot_hdmi:
				draw_label("reboot - HDMI? [y / n]", state.vis_params.center_f, .Center)
			}
		}
		free_all(context.temp_allocator)
	}

	exit_code := 0

	#partial switch state.quit_action {
	case .quit:
		if (rl.IsKeyDown(rl.KeyboardKey.LEFT_ALT) || rl.IsKeyDown(rl.KeyboardKey.RIGHT_ALT)) {
			exit_code = 1
		}
	case .request_reboot_composite_pal:
		exit_code = 21
	case .request_reboot_composite_ntsc:
		exit_code = 22
	case .request_reboot_hdmi:
		exit_code = 23
	}

	defer os.exit(exit_code)
}
