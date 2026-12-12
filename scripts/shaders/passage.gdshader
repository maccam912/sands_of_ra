shader_type canvas_item;
render_mode unshaded;
uniform float progress;
uniform vec3 gold : source_color;
uniform bool reverse;
uniform bool quiet;

float grit(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*.1031);
	q += dot(q, q.yzx+33.33);
	return fract((q.x + q.y)*q.z);
}

void fragment(){
	float t = progress;
	float u = reverse ? (1.-UV.y) : UV.y;
	float x = UV.x;
	float grain = grit(floor(FRAGCOORD.xy*.52));
	float wind = sin(x*4.2 + t*5.)*.071 + sin(x*7.1-t*3.)*.029;
	float edge = (t*3.4 - .36) - (1.-u+wind);
	float d = min(edge,1.68-edge);
	float alpha = smoothstep(-.075,.12,d+.17*(grain-.5));
	float sand = 1.-smoothstep(-.04,.18,d);
	float secondary = .05 + .15*sin(6.*x+u*11.+t*5.);
	vec3 blue = mix(vec3(.018,.05,.114),vec3(.105,.25,.28),u*.77+secondary);
	vec3 color = blue + gold * (sand*(.23+.93*grain)+.16*exp(-abs(d-.18)*108.));
	if (quiet) {
		color = blue;
		alpha = 1.0 - smoothstep(.0,.5,abs(t-.5));
	}
	COLOR = vec4(color,alpha);
}
