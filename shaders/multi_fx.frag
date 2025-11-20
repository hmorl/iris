#ifdef GL_ES
precision mediump float;
#endif

uniform sampler2D u_texture;
uniform vec2 u_resolution;

uniform float u_time;

uniform bool u_enablePixelate;
uniform int u_pixelateAmount;

uniform bool u_enableWarp;
uniform vec2 u_warpPos;

uniform bool u_enableSphere;

uniform bool u_enableGrayscale;
uniform bool u_enableBloom;

in vec2 fragTexCoord;
out vec4 fragCol;

vec2 warp(vec2 p){
    // adapted from https://www.shadertoy.com/view/mdjyWK

    vec2 center=u_warpPos;

    float radius=.7;
    float strength=1.9;

    p-=center;

    float d=length(p);
    d/=radius;

    float dPow=pow(d,2.);    
    float dRev=strength/(1.+dPow);

    p*=dRev;
    p+=center;

    return p;
}

vec4 bloom(vec4 color, sampler2D tex, vec2 uv, vec2 resolution) {
    float bloomThreshold = 0.2;
    float bloomIntensity = 2.0;

    vec4 bloom = vec4(0.0);
    
    // Simple box blur for bloom
    vec2 texelSize = 1.0 / resolution;
    float radius = 3.0;
    
    for (float x = -radius; x <= radius; x++) {
        for (float y = -radius; y <= radius; y++) {
            vec2 offset = vec2(x, y) * texelSize;
            vec4 sample = texture(tex, uv + offset);
            
            // Extract bright pixels above threshold
            float brightness = dot(sample.rgb, vec3(0.299, 0.587, 0.114));
            if (brightness > bloomThreshold) {
                bloom += sample * (brightness - bloomThreshold);
            }
        }
    }
    
    bloom /= (radius * 2.0 + 1.0) * (radius * 2.0 + 1.0);
    return color + bloom * bloomIntensity;
}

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

void main()
{
    vec2 uv = fragTexCoord;

    if (u_enablePixelate) {
        vec2 abs_coord = uv * u_resolution;
        vec2 downsampled = floor(abs_coord / float(u_pixelateAmount)) * float(u_pixelateAmount);
        uv = downsampled / u_resolution;
    }

    if (u_enableWarp) {
        uv = warp(uv);
    }

    bool drawBg = false;

    if (u_enableSphere) {
        vec2 coord = (uv - 0.5) * 2.0;
        coord.x *= u_resolution.x / u_resolution.y;

        float dist = length(coord);
        // float radius = 0.7 + (hash(uv) * 0.25) - 0.25; // this is cool

        float radius = 0.7 + noise(coord * 0.5) * 0.8;
        if (dist > radius) {
            drawBg = true;
        } else {
            float z = sqrt(radius * radius - dist * dist);
            vec3 spherePos = normalize(vec3(coord.x, coord.y, z));
            // float rotation = 3.14159265 / 4.0; // 45 degrees
            float rotation = u_time;
            float cosR = cos(rotation);
            float sinR = sin(rotation);

            vec3 rotated = vec3(
                spherePos.x * cosR - spherePos.z * sinR,
                spherePos.y,
                spherePos.x * sinR + spherePos.z * cosR
            );
            
            float theta = atan(rotated.x, rotated.z);
            float phi = asin(rotated.y);
            vec2 texCoord = vec2(
                theta / (2.0 * 3.14159265) + 0.5,
                phi / 3.14159265 + 0.5
            );
            uv = texCoord;
        }
    }

    if (drawBg) {
        fragCol = vec4(0.1, 0.1, 0.15, 1.0);
    } else {
        fragCol = texture(u_texture, uv);
    }

    if (u_enableBloom && !drawBg) {
        fragCol = bloom(fragCol, u_texture, uv, u_resolution);
    }

    if (u_enableGrayscale) {
        float gray = dot(fragCol.rgb, vec3(0.299, 0.587, 0.114));

        float constrast = 1.8;
        gray = ((gray - 0.5) * constrast) + 0.5;
        gray = clamp(gray, 0.0, 1.0);

        fragCol = vec4(vec3(gray), fragCol.a);
    }
}