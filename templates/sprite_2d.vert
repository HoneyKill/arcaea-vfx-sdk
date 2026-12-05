/** Cocos applies the node transform when batching sprite vertices. CC_PMatrix projects the transformed position. */
attribute vec4 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;

varying vec2 v_uv;
varying vec2 v_screen;
varying vec4 v_tint;

void main() {
    gl_Position = CC_PMatrix * a_position;
    v_uv = a_texCoord;
    v_screen = (gl_Position.xy / gl_Position.w) * 0.5 + 0.5;
    v_tint = a_color;
}
