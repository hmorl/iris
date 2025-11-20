package iris

import "core:image"
import "core:log"
import "core:math/ease"
import "core:os/os2"
import "core:slice"
import "core:sort"
// ┌─┐ ┌┬┐ ┌┐  ┬─┐ ┌─┐ ┌─┐ ┬ ┌─┐ 
// ├─┤ │││ ├┴┐ ├┬┘ │ │ └─┐ │ ├─┤ 
// ┴ ┴ ┴ ┴ └─┘ ┴└─ └─┘ └─┘ ┴ ┴ ┴ 

import sml_arr "core:container/small_array"
import "core:fmt"
import "core:math"
import "core:math/noise"
import "core:math/rand"
// import "core:path/filepath"
import "core:strings"
import "core:time"

import rl "vendor:raylib"

import vf "../vendor/libvidframe"

Scene_Ambrosia_State :: struct {
	shader:           rl.Shader,
	prev_texture:     rl.RenderTexture2D,
	current_colour:   rl.Vector4,
	col_timer:        Timer,
	angle:            f32,
	glitch_amt:       rl.Vector2,
	pos:              rl.Vector2,
	pos2:             rl.Vector2,
	lfo_start_time:   time.Time,
	drop_size:        f32,
	video_ctx:        vf.Video_Context,
	video_frame:      ^vf.Video_Frame,
	video_texture:    rl.Texture2D,
	video_start_time: f64,
	video_filepath:   string,
	next_timestamp:   f64,
	has_next_frame:   bool,
	param1:           Action_Param,
	param2:           Action_Param,
	param3:           Action_Param,
}


switch_video :: proc(state: ^Scene_Ambrosia_State) {
	rl.UnloadTexture(state.video_texture)
	vf.destroy_frame(state.video_frame)
	vf.close(&state.video_ctx)

	w := os2.walker_create("/Users/hm/Documents/iris")
	defer os2.walker_destroy(&w)

	videos: sml_arr.Small_Array(32, string)

	for file_info in os2.walker_walk(&w) {
		if (strings.has_suffix(file_info.name, ".mov") ||
			   strings.has_suffix(file_info.name, ".mp4")) {
			path, _ := strings.clone(file_info.fullpath)
			print("available video: ", path)
			sml_arr.append(&videos, path)
		}
	}

	sort.quick_sort(videos.data[:videos.len])

	for i in videos.data {
		print("sorted vid: ", i)
	}


	idx, found := slice.binary_search(sml_arr.slice(&videos), state.video_filepath)

	next_idx := idx + 1
	if (found && next_idx < sml_arr.len(videos)) {
		state.video_filepath = sml_arr.get(videos, next_idx)
		print(next_idx, state.video_filepath)
	} else {
		state.video_filepath = slice.first(videos.data[:])
		print("going back")
	}

	// video_path := rand.choice(videos.data[:])
	// state.video_filepath = video_path
	path_c := strings.clone_to_cstring(state.video_filepath, context.temp_allocator)
	print("Switching to: ", state.video_filepath)

	result := vf.open(&state.video_ctx, path_c)

	state.video_frame = vf.create_frame(&state.video_ctx)


	start_s := rand.float64() * vf.get_duration(&state.video_ctx)
	log.info("Seeking to: ", start_s)
	result = vf.seek_frame(&state.video_ctx, start_s)

	result = vf.read_next_frame(&state.video_ctx, state.video_frame)
	state.video_texture = rl.LoadTextureFromImage(
		{
			state.video_frame.data,
			state.video_frame.width,
			state.video_frame.height,
			1,
			.UNCOMPRESSED_R8G8B8,
		},
	)

	result = vf.read_next_frame(&state.video_ctx, state.video_frame)

	if (result == vf.Result.SUCCESS) {
		state.has_next_frame = true
		state.next_timestamp = -1
		// video_time := rl.GetTime() - st8.video_start_time
		state.video_start_time = rl.GetTime() - start_s
	} else {
		state.has_next_frame = false
	}

}

make_scene_ambrosia :: proc(params: Params) -> Scene {
	scene: Scene
	scene.name = "AMBROSIA"

	state := new(Scene_Ambrosia_State)
	state.shader = iris_load_shader("../shaders/ink.frag")
	state.prev_texture = rl.LoadRenderTexture(params.width, params.height)

	rl.SetTextureFilter(state.prev_texture.texture, rl.TextureFilter.BILINEAR)

	state.angle = math.PI / 2
	c := rand_col_f()
	state.current_colour = {c.r, c.g, c.b, 1.0}

	timer_init(&state.col_timer, time.Millisecond * 694)
	timer_start(&state.col_timer)

	scene.data = state
	scene.draw = Draw_Scene_Proc(scene_ambrosia_draw)
	scene.deinit = Deinit_Scene_Proc(scene_ambrosia_deinit)

	w := os2.walker_create(params.iris_dir)
	defer os2.walker_destroy(&w)

	videos: sml_arr.Small_Array(8, string)

	for file_info in os2.walker_walk(&w) {
		if (strings.has_suffix(file_info.name, ".mov") ||
			   strings.has_suffix(file_info.name, ".mp4")) {
			path, _ := strings.clone(file_info.fullpath)

			// if (!strings.contains(path, "all-2")) {
			// 	continue
			// }

			sml_arr.append(&videos, path)
		}
	}

	// Handle error if one happened during iteration at the end:
	if path, err := os2.walker_error(&w); err != nil {
		fmt.eprintfln("failed walking %s: %v", path, err)
	}

	video_path := rand.choice(videos.data[:])
	print(video_path)
	// video_path := filepath.join({params.iris_dir, "congrats/vid2a.mov"}, context.temp_allocator)
	path_c := strings.clone_to_cstring(video_path, context.temp_allocator)

	result := vf.open(&state.video_ctx, path_c)

	if (result != vf.Result.SUCCESS) {
		log.error("Failed to open video")
		return scene
	}

	state.video_frame = vf.create_frame(&state.video_ctx)

	result = vf.read_next_frame(&state.video_ctx, state.video_frame)

	state.video_texture = rl.LoadTextureFromImage(
		{
			state.video_frame.data,
			state.video_frame.width,
			state.video_frame.height,
			1,
			.UNCOMPRESSED_R8G8B8,
		},
	)

	result = vf.read_next_frame(&state.video_ctx, state.video_frame)

	if (result == vf.Result.SUCCESS) {
		state.has_next_frame = true
		state.next_timestamp = state.video_frame.timestamp
	} else {
		state.has_next_frame = false
	}

	state.video_start_time = rl.GetTime()
	return scene
}

next_col :: proc(theta: f32) -> rl.Color {
	hue: f32 = math.mod(rand.float32() * 120.0 + theta * 360.0, 360.0)
	sat: f32 = 1.0
	bri: f32 = 1.0

	return rl.ColorFromHSV(hue, sat, bri)
}

scene_ambrosia_draw :: proc(
	st8: ^Scene_Ambrosia_State,
	params: Params,
	texture: rl.RenderTexture2D,
) {
	if (params.trigger) {
		then := rl.GetTime()
		switch_video(st8)
		now := rl.GetTime()
		print("took: ", (now - then) * 1000)
	}

	// v := interp(ease.Ease.Cubic_In_Out, prev, st8.param3, phase)

	if (params.scene_params[0].is_new) {
		st8.param1 = params.scene_params[0].param
	}
	if (params.scene_params[1].is_new) {
		st8.param2 = params.scene_params[1].param
	}
	if (params.scene_params[2].is_new) {
		st8.param3 = params.scene_params[2].param
	}

	if (rl.IsWindowResized()) {
		resize_render_texture(&st8.prev_texture, params.width, params.height)
	}

	video_time := rl.GetTime() - st8.video_start_time

	if st8.has_next_frame && video_time >= st8.next_timestamp {
		rl.UpdateTexture(st8.video_texture, st8.video_frame.data)

		if vf.read_next_frame(&st8.video_ctx, st8.video_frame) == vf.Result.SUCCESS {
			st8.next_timestamp = st8.video_frame.timestamp
		} else {
			vf.seek_frame(&st8.video_ctx, 0.0)
			st8.next_timestamp = -1
			st8.video_start_time = rl.GetTime()
		}
	}

	set_shader_uniform(st8.shader, "u_resolution", rl.Vector2{params.width_f, params.height_f})
	set_shader_uniform(st8.shader, "u_addDrop", true)

	if (params.mouse_down) {
		st8.glitch_amt += params.mouse_delta / 1000
		st8.glitch_amt = rl.Vector2Clamp(st8.glitch_amt, {-1, -1}, {1, 1})

		st8.pos = params.mouse_pos
	} else {
		lfo_1 := lfo(0.28, Lfo_Shape.rand, rand_id = 123)
		lfo_2 := lfo(0.3, Lfo_Shape.rand, rand_id = 42)
		glitch_x := map_val(lfo_1, 0, 1, -0.07, 0.05)
		glitch_y := map_val(lfo_2, 0, 1, -0.07, 0.05)
		st8.glitch_amt = {f32(glitch_x), f32(glitch_y)}

		st8.angle += 0.0005 + params.centroid_smooth * 3 * params.dt
		st8.pos = 300 * lissajous(st8.angle) + params.center_f
	}

	st8.pos2 = {
		f32(lfo(0.25, Lfo_Shape.rand, rand_id = 97)) * params.width_f,
		f32(lfo(0.22, Lfo_Shape.rand, rand_id = 56)) * params.height_f,
	}

	set_shader_uniform(st8.shader, "u_glitchXY", st8.glitch_amt)
	set_shader_uniform(st8.shader, "u_dropPos", st8.pos)
	set_shader_uniform(st8.shader, "u_dropPos2", st8.pos2)

	drop_size := map_val(params.rms_smooth, 0, 0.1, 15, 300)
	// print("mapped_rms: ", drop_size)
	// drop_size := smooth_val(st8.drop_size, mapped_rms, 0)

	multiplier := cast(f32)st8.param1.value / cast(f32)(st8.param1.range + 1)
	drop_size *= multiplier

	set_shader_uniform(st8.shader, "u_dropRadius", drop_size)

	// lll := cast(f32)lfo(0.02)
	// print(lll)
	lll := st8.param2.value / (st8.param2.range - 1)
	set_shader_uniform(st8.shader, "u_diffuse", lll)
	if (timer_update(&st8.col_timer)) {
		lfo := lfo(0.03, Lfo_Shape.saw_up, 0.4, st8.lfo_start_time)
		next_col := next_col(f32(lfo))
		c := rl.ColorNormalize(next_col)
		st8.current_colour = {c.r, c.g, c.b, c.a}
		set_shader_uniform(st8.shader, "u_dropCol", st8.current_colour)
	}

	{
		rl.BeginTextureMode(texture)
		defer rl.EndTextureMode()

		rl.ClearBackground(rl.BLACK)

		rl.BeginShaderMode(st8.shader)
		defer rl.EndShaderMode()

		set_shader_uniform(st8.shader, "u_inputImage", st8.video_texture)
		set_shader_uniform(st8.shader, "u_prevTexture", st8.prev_texture.texture)

		rl.DrawRectangle(0, 0, texture.texture.width, texture.texture.height, rl.WHITE)
	}

	{
		img := rl.LoadImageFromTexture(texture.texture)
		defer rl.UnloadImage(img)

		rl.ImageFlipVertical(&img)

		if (params.trigger) {
			rl.ImageClearBackground(&img, rl.BLACK)
		}

		rl.UpdateTexture(st8.prev_texture.texture, img.data)
	}
}

scene_ambrosia_deinit :: proc(state: ^Scene_Ambrosia_State) {
	rl.UnloadShader(state.shader)
	rl.UnloadRenderTexture(state.prev_texture)
	vf.destroy_frame(state.video_frame)
	vf.close(&state.video_ctx)
	rl.UnloadTexture(state.video_texture)
	free(state)
}
