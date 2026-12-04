#version 440

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;

layout(std140, binding = 0) uniform LampParameters {
    mat4 qt_Matrix;
    float qt_Opacity;
    float unfold;
    vec2 panelSize;
    vec4 mouthBounds;
    float bottomOrigin;
    float cornerPinned;
    vec2 cornerPosition;
    float elasticity;
    float slideOffset;
    float holdSlideEdge;
} lamp;

void main() {
    vec2 uv = qt_MultiTexCoord0;
    float progress = clamp(lamp.unfold, 0.0, 1.0);
    vec2 size = max(lamp.panelSize, vec2(1.0));

    // The far edge unfurls first while the rows near the mouth stay narrow.
    float row = mix(uv.y, 1.0 - uv.y, lamp.bottomOrigin);
    float pull = smoothstep(0.0, 1.0, progress * 1.34 - (1.0 - row) * 0.34);
    float lift = smoothstep(0.0, 1.0, progress);
    float width = mix(lamp.mouthBounds.z, size.x, pull);

    float origin = lamp.mouthBounds.x + lamp.mouthBounds.z * 0.5;
    float center = mix(origin, size.x * 0.5, pull);
    float wave = sin(3.14159265 * progress) * sin(3.14159265 * row);
    float bend = (size.x * 0.5 - origin) * 0.22 * wave;
    center = clamp(center + bend, width * 0.5, size.x - width * 0.5);

    float x = center + (uv.x - 0.5) * width;
    float y = mix(lamp.mouthBounds.y + lamp.mouthBounds.w * uv.y, size.y * uv.y, lift);
    y += (uv.x - 0.5) * min(size.y * 0.075, 62.0) * wave;

    if (lamp.cornerPinned > 0.5) {
        // Vertices on either attached edge keep that screen coordinate.
        vec2 offset = qt_Vertex.xy - lamp.cornerPosition;
        float heightScale = mix(lamp.mouthBounds.w / size.y, 1.0, lift);
        float flex = 1.0 + 0.13 * wave * sin(3.14159265 * uv.x);
        x = lamp.cornerPosition.x + offset.x * width / size.x;
        y = lamp.cornerPosition.y + offset.y * heightScale * flex;
    }

    float slideTravel = lamp.slideOffset;
    if (lamp.holdSlideEdge > 0.5) {
        // During the rebound, keep the screen edge fixed and ease into the moving body.
        float distanceFromEdge = (qt_Vertex.y - lamp.cornerPosition.y)
            * mix(1.0, -1.0, lamp.bottomOrigin);
        slideTravel *= smoothstep(0.0, min(28.0, size.y * 0.25), distanceFromEdge);
    }
    vec2 slide = qt_Vertex.xy + vec2(0.0, slideTravel);
    vec2 position = mix(slide, vec2(x, y), lamp.elasticity);
    qt_TexCoord0 = uv;
    gl_Position = lamp.qt_Matrix * vec4(position, qt_Vertex.z, qt_Vertex.w);
}
