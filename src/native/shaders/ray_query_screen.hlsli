// Shared screen-space ray query API for post effects.
//
// This is a software ray-query API over the current frame's linear depth
// buffer. It is portable across the D3D12 and Vulkan raster backends, but it
// cannot see off-screen geometry or geometry hidden from the depth buffer.
// It does not use DXR/Vulkan acceleration structures.

#define SKATE_RAY_QUERY_MISS 0
#define SKATE_RAY_QUERY_HIT 1
#define SKATE_RAY_QUERY_SCREEN_EXIT 2
#define SKATE_RAY_QUERY_THICKNESS_REJECT 3

struct SkateScreenRay {
  float3 origin_view;
  float3 direction_view;
  float max_distance;
  float thickness;
  float steps;
  float jitter;
};

struct SkateScreenRayHit {
  float2 uv;
  float distance;
  float view_depth;
  float depth_gap;
  uint status;
};

float2 SkateRayViewUv(float3 position, float4 projection) {
  float2 ndc = float2(position.x * projection.x / position.z,
                      position.y * projection.y / position.z);
  return float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
}

SkateScreenRayHit SkateTraceScreenRay(SkateScreenRay ray, float4 projection) {
  SkateScreenRayHit result;
  result.uv = 0.0f;
  result.distance = 0.0f;
  result.view_depth = 0.0f;
  result.depth_gap = 0.0f;
  result.status = SKATE_RAY_QUERY_MISS;

  float3 origin = ray.origin_view;
  float3 direction = normalize(ray.direction_view);
  float t_far = ray.max_distance;
  if (direction.z < 0.0f) {
    t_far = min(t_far, (origin.z - 0.2f) / -direction.z);
  }
  t_far = max(t_far, 0.05f);
  float3 endpoint = origin + direction * t_far;
  float2 uv0 = SkateRayViewUv(origin, projection);
  float2 uv1 = SkateRayViewUv(endpoint, projection);
  float2 segment = uv1 - uv0;

  // Clip the screen segment to the viewport rectangle.
  float s_max = 1.0f;
  if (segment.x > 1e-6f) {
    s_max = min(s_max, (1.0f - uv0.x) / segment.x);
  } else if (segment.x < -1e-6f) {
    s_max = min(s_max, -uv0.x / segment.x);
  }
  if (segment.y > 1e-6f) {
    s_max = min(s_max, (1.0f - uv0.y) / segment.y);
  } else if (segment.y < -1e-6f) {
    s_max = min(s_max, -uv0.y / segment.y);
  }
  if (s_max <= 0.0f || dot(segment, segment) < 1e-10f) {
    result.status = SKATE_RAY_QUERY_SCREEN_EXIT;
    return result;
  }

  // Reciprocal depth is linear along a projected 3D line. This lets the
  // query march uniformly in screen space without skipping thin features.
  float w0 = 1.0f / origin.z;
  float w1 = 1.0f / endpoint.z;
  float steps = max(ray.steps, 8.0f);
  float s_prev = 0.0f;
  bool thickness_rejected = false;
  [loop] for (int k = 0; k < 64; ++k) {
    if (k >= (int)steps) {
      break;
    }
    float s = (float(k) + 0.5f + ray.jitter) / steps * s_max;
    float2 uv = uv0 + segment * s;
    float ray_z = 1.0f / lerp(w0, w1, s);
    float scene_z = tex1.SampleLevel(smp_point, uv, 0);
    float depth_gap = ray_z - scene_z;
    if (depth_gap > 0.0f) {
      float hit_s = s;
      float hit_z = ray_z;
      float hit_gap = depth_gap;
      float lo = s_prev;
      float hi = s;
      [unroll] for (int refine = 0; refine < 6; ++refine) {
        float mid = 0.5f * (lo + hi);
        float2 mid_uv = uv0 + segment * mid;
        float mid_ray_z = 1.0f / lerp(w0, w1, mid);
        float mid_gap = mid_ray_z - tex1.SampleLevel(smp_point, mid_uv, 0);
        if (mid_gap > 0.0f) {
          hi = mid;
          hit_s = mid;
          hit_z = mid_ray_z;
          hit_gap = mid_gap;
        } else {
          lo = mid;
        }
      }
      float allowed_gap = ray.thickness * (1.0f + hit_z * 0.03f);
      if (hit_gap < allowed_gap) {
        result.uv = uv0 + segment * hit_s;
        result.distance = t_far * hit_s;
        result.view_depth = hit_z;
        result.depth_gap = hit_gap;
        result.status = SKATE_RAY_QUERY_HIT;
        return result;
      }
      thickness_rejected = true;
    }
    s_prev = s;
  }
  if (thickness_rejected) {
    result.status = SKATE_RAY_QUERY_THICKNESS_REJECT;
  }
  return result;
}
