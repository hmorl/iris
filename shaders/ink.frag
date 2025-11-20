#ifdef GL_ES
precision mediump float;
#endif

uniform bool u_addDrop;
uniform vec2 u_dropPos;
uniform vec2 u_dropPos2;
uniform vec4 u_dropCol;
uniform vec2 u_resolution;
uniform float u_dropRadius;
uniform sampler2D u_prevTexture;
uniform sampler2D u_inputImage;
uniform float u_diffuse;
uniform vec2 u_glitchXY;
uniform float u_displaceBlend; // 0 = original, 1 = fully displaced

out vec4 fragCol;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));

    float x1 = mix(a, b, f.x);
    float x2 = mix(c, d, f.x);
    return mix(x1, x2, f.y);
}

vec4 blur(sampler2D tex, vec2 uv, vec2 res) {
    vec4 col = vec4(0);

    vec2 scale =  1.0 / res;

    col += texture(tex, uv + vec2(-1.0,-1.0) * scale) * 1.0f;
    col += texture(tex, uv + vec2(-1.0, 0.0) * scale) * 2.0f;
    col += texture(tex, uv + vec2(-1.0, 1.0) * scale) * 1.0f;
    col += texture(tex, uv + vec2( 0.0,-1.0) * scale) * 2.0f;
    col += texture(tex, uv + vec2( 0.0, 0.0) * scale) * 4.0f;
    col += texture(tex, uv + vec2( 0.0, 1.0) * scale) * 2.0f;
    col += texture(tex, uv + vec2( 1.0,-1.0) * scale) * 1.0f;
    col += texture(tex, uv + vec2( 1.0, 0.0) * scale) * 2.0f;
    col += texture(tex, uv + vec2( 1.0, 1.0) * scale) * 1.0f;
    col /= 16.0f;

    return col;
}

vec4 marble(sampler2D tex, sampler2D inputTex, vec2 res, vec2 pixel_pos, vec2 drop_pos, vec2 drop_pos_2, vec4 colour, float radius, float diffuse) {
    float dist = distance(pixel_pos, drop_pos);	
    float n = noise((pixel_pos - drop_pos) * 0.02 + u_glitchXY.x * 20) * 25.0;
    dist += n;
    float mask = step(0.0, (radius*2.0)-dist);

    float dist2 = distance(pixel_pos, drop_pos_2);	
    float n2 = noise((pixel_pos - drop_pos_2) * 0.02 + u_glitchXY.y * 20) * 25.0;
    dist2 += n2;

    //combine mask:
    mask += step(0.0, radius-dist2);
    mask = clamp(mask, 0.0, 1.0);

    if (mask > 0.0) {
        vec2 uv = pixel_pos / res;
        vec4 texColor = texture(inputTex, uv);
        return vec4(texColor.rgb, texColor.a * mask);
        // return vec4(colour.rgb, colour.a * mask);
    } else {
        // return vec4(0.0);
		float epsilon = 0.001;
		
		// Calculate displacement from first drop
		float factor1 = 1.0 - (radius * radius) / (dist * dist + epsilon);
		vec2 displacement1 = (pixel_pos - drop_pos) * (1.0 - factor1);
		
		// Calculate displacement from second drop
		float factor2 = 1.0 - (radius * radius) / (dist2 * dist2 + epsilon);
		vec2 displacement2 = (pixel_pos - drop_pos_2) * (1.0 - factor2);
		
		// Combine displacements and apply to position
		vec2 displaced_pos = pixel_pos - displacement1 - displacement2;

        vec4 displaced_col = texture(tex, displaced_pos / res);
        vec4 original_col = texture(tex, pixel_pos / res);

        return mix(displaced_col, original_col, clamp(diffuse, 0.0, 1.0));
	}
}

void main() {
	vec2 fragCoord = vec2(gl_FragCoord.x, u_resolution.y - gl_FragCoord.y);
	vec2 res = u_resolution + u_glitchXY * (u_resolution / 8.0);
    vec2 uv = fragCoord / res;

	if (u_addDrop) {
	    fragCol = marble(u_prevTexture, u_inputImage, res, fragCoord, u_dropPos, u_dropPos2, u_dropCol, u_dropRadius, u_diffuse);
    } else {
	    fragCol = texture(u_prevTexture, uv);
	}
}
