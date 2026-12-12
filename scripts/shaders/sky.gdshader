shader_type canvas_item;
render_mode unshaded;

uniform float tempo;
uniform vec4 window;
uniform float shade;
uniform float current;
uniform float waterline;
uniform vec3 accent : source_color;
uniform float pulse;

void fragment(){
	vec2 p = (UV - window.xy) / window.zw;
	// A glancing reflection that runs only along the waterline.
	float water = smoothstep(waterline, waterline + .068, p.y);
	float wave = sin(p.y*275.0 + tempo*1.4 + p.x*11.0) *
	             sin(p.y*99.0 - tempo*1.2 + p.x*13.0);
	float shaft = 0.5 + 0.5*sin(9.0*p.x + 4.0*p.y + 0.34*tempo + current);
	vec3 color = COLOR.rgb;
	color += water * pow(abs(wave), 5.) * vec3(.19,.15,.10) * (0.2+color.r);
	color += accent * pow(shaft, 5.) * .055 * (1.-p.y);
	vec2 d = p - vec2(.5,.39);
	float edge = smoothstep(.13,.78,length(d));
	float shadow = .08 + .32*edge + shade*(.22+.22*smoothstep(.14,.6,p.y));
	vec3 ink = vec3(.012,.032,.085);
	color = mix(color,ink,shadow);
	color += accent*(.11*pulse)*(1.0-edge);
	COLOR = vec4(color, COLOR.a);
}
