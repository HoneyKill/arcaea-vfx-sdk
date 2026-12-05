/** Cocos batches transformed sprite vertices, so CC_PMatrix supplies the projection.
 * Compute perspective-correct screen UVs in the fragment shader with
 *     vec2 scr = (v_clip.xy / max(0.0001, v_clip.w)) * 0.5 + 0.5;
 * Pass TextureFlag.StraightAlpha to bindShader for straight-alpha output on native sprites.
 */
attribute vec4 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;

varying vec2 v_uv;
varying vec4 v_clip;
varying vec4 v_tint;

void main() {
    gl_Position = CC_PMatrix * a_position;
    v_uv = a_texCoord;
    v_clip = gl_Position;
    v_tint = a_color;
}
