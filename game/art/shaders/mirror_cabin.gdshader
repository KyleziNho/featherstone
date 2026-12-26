shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// Our own cabin as the mirrors see it. Colour and daylight are painted into the mesh.
uniform float light = 1.0;
void fragment() { ALBEDO = COLOR.rgb * light; }
