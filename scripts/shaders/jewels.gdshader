shader_type canvas_item;
render_mode unshaded;

uniform float tempo;
uniform vec3 glint : source_color;
uniform float surge;
uniform float lacquer;
varying vec2 location;

void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX, 0., 1.)).xy;
}

void fragment() {
	// Atlas samples only. This CanvasItem also draws shapes, text and light.
	if (abs(TEXTURE_PIXEL_SIZE.x*1536.0 - 1.0) < .0001 &&
	    abs(TEXTURE_PIXEL_SIZE.y*1024.0 - 1.0) < .0001 &&
	    dot(COLOR.rgb,vec3(1.0)) > 0.025) {
		vec2 p = fract(UV*vec2(3.,2.)) - .5;
		float slope = p.y + .18 * p.x - .56 * p.x*p.x;
		float bevel = (1.0-smoothstep(-.18,-.09,slope))*smoothstep(-.5,-.26,p.y);
		float light = sin(tempo*1.83 - location.x*.008 - location.y*.005);
		float streak = fract((location.x + location.y*.48)*.00050 - tempo*.165);
		float spec = 1.-smoothstep(.0,.019+surge*.026,abs(streak-.47));
		float rim = pow(max(0., 1.-abs(slope+.12+light*.04)*7.),3.);
		vec3 tint = mix(vec3(1.),glint,.44);
		COLOR.rgb *= vec3(1.) - .055*smoothstep(.07,.36,p.y);
		COLOR.rgb += tint * (spec*(.26+surge*.15)+bevel*.1+rim*.11);
		COLOR.rgb += glint * lacquer * (0.09+0.12*light)*bevel;
	}
}
