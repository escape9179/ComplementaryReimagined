#ifndef INCLUDE_PTGI_LIGHTING
#define INCLUDE_PTGI_LIGHTING

uniform usampler3D ptgi_voxel_sampler;

#include "/lib/voxelization/ptgiVoxelization.glsl"

vec3 CosineWeightedHemisphere(vec3 normal, vec3 seed);

vec2 Hash23(vec3 p3) {
    p3 = fract(p3 * vec3(.1031, .1030, .0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

vec3 CosineWeightedHemisphere(vec3 normal, vec3 seed) {
    vec2 r = Hash23(seed);
    float r1 = r.x;
    float r2 = r.y;
    
    float phi = 2.0 * 3.14159265 * r1;
    float cosTheta = sqrt(1.0 - r2);
    float sinTheta = sqrt(r2);
    vec3 localDir = vec3(cos(phi) * sinTheta, sin(phi) * sinTheta, cosTheta);
    
    vec3 up = abs(normal.z) < 0.999 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
    vec3 tangent = normalize(cross(up, normal));
    vec3 bitangent = cross(normal, tangent);
    
    return normalize(tangent * localDir.x + bitangent * localDir.y + normal * localDir.z);
}

bool TraceRayDDA(vec3 startPos, vec3 dir, out uint hitData, out vec3 hitNormal, out float hitDist) {
    vec3 voxelStart = PlayerToPTGIVoxel(startPos);
    ivec3 mapPos = ivec3(floor(voxelStart));
    
    vec3 deltaDist = abs(1.0 / dir);
    ivec3 rayStep = ivec3(sign(dir));
    vec3 sideDist = (sign(dir) * (vec3(mapPos) - voxelStart) + (sign(dir) * 0.5) + 0.5) * deltaDist;
    
    bvec3 mask = bvec3(false);
    
    for (int i = 0; i < 32; i++) {
        if (mapPos.x < 0 || mapPos.x >= 128 || mapPos.y < 0 || mapPos.y >= 128 || mapPos.z < 0 || mapPos.z >= 128) break;
        
        hitData = texelFetch(ptgi_voxel_sampler, mapPos, 0).r;
        if ((hitData & (1u << 31)) != 0u || ((hitData >> 8) & 255u) > 0u || (hitData & (1u << 2)) != 0u || (hitData & (1u << 3)) != 0u) {
            bool isSolid = (hitData & (1u << 31)) != 0u;
            bool isLava = (hitData & (1u << 0)) != 0u;
            bool isTorch = (hitData & (1u << 1)) != 0u;
            bool isEntityAABB = !isSolid && (hitData & (1u << 2)) != 0u;
            bool isComplexBitmask = !isSolid && (hitData & (1u << 3)) != 0u;
            bool validHit = true;
            bool useSubNormal = false;
            
            // Sub-voxel proxies to let rays pass cleanly through empty voxel air 
            // surrounding sub-blocks like Torches (cylinders) or Lava (flat 0.875 bounds).
            if (isEntityAABB) {
                uint minX = (hitData >> 23) & 15u;
                uint minY = (hitData >> 19) & 15u;
                uint minZ = (hitData >> 15) & 15u;
                uint maxX = (hitData >> 11) & 15u;
                uint maxY = (hitData >> 7)  & 15u;
                uint maxZ = (hitData >> 3)  & 15u;
                
                vec3 boxMin = vec3(mapPos) + vec3(minX, minY, minZ) / 15.0;
                vec3 boxMax = vec3(mapPos) + vec3(maxX, maxY, maxZ) / 15.0;
                
                boxMin -= 0.01;
                boxMax += 0.01;
                
                vec3 invDir = 1.0 / dir;
                vec3 t0 = (boxMin - voxelStart) * invDir;
                vec3 t1 = (boxMax - voxelStart) * invDir;
                
                vec3 tmin = min(t0, t1);
                vec3 tmax = max(t0, t1);
                
                float tNear = max(max(tmin.x, tmin.y), tmin.z);
                float tFar = min(min(tmax.x, tmax.y), tmax.z);
                
                if (tNear > tFar || tFar < 0.0) {
                    validHit = false; 
                } else if (tNear > 0.0) {
                    useSubNormal = true;
                    hitNormal = vec3(0.0);
                    if (tNear == tmin.x) hitNormal.x = -sign(dir.x);
                    else if (tNear == tmin.y) hitNormal.y = -sign(dir.y);
                    else hitNormal.z = -sign(dir.z);
                }
            } else if (isComplexBitmask) {
                vec3 invDir = 1.0 / dir;
                vec3 boxMin = vec3(mapPos);
                vec3 boxMax = vec3(mapPos) + 1.0;
                
                vec3 t0 = (boxMin - voxelStart) * invDir;
                vec3 t1 = (boxMax - voxelStart) * invDir;
                
                vec3 tmin = min(t0, t1);
                vec3 tmax = max(t0, t1);
                
                float tNear = max(max(tmin.x, tmin.y), tmin.z);
                float tFar = min(min(tmax.x, tmax.y), tmax.z);
                
                if (tNear > tFar || tFar < 0.0) {
                    validHit = false; 
                } else {
                    tNear = max(0.0, tNear);
                    float tLen = tFar - tNear;
                    
                    validHit = false;
                    for (float t = 0.05; t < tLen; t += 0.15) {
                        vec3 subP = fract(voxelStart + dir * (tNear + t));
                        uvec3 sub3 = uvec3(clamp(subP * 3.0, 0.0, 2.999));
                        uint bitIndex = 4u + sub3.x + sub3.y * 3u + sub3.z * 9u;
                        
                        if ((hitData & (1u << bitIndex)) != 0u) {
                            validHit = true;
                            useSubNormal = true;
                            
                            vec3 loc = fract(subP * 3.0) - 0.5;
                            vec3 absLoc = abs(loc);
                            hitNormal = vec3(0.0);
                            if (absLoc.x > absLoc.y && absLoc.x > absLoc.z) hitNormal.x = sign(loc.x);
                            else if (absLoc.y > absLoc.z) hitNormal.y = sign(loc.y);
                            else hitNormal.z = sign(loc.z);
                            
                            break;
                        }
                    }
                }
            } else if (isTorch) {
                vec3 voxelCenter = vec3(mapPos) + 0.5;
                float distToCore = length(cross(dir, voxelCenter - voxelStart));
                if (distToCore > 0.3) validHit = false; 
            } else if (isLava && !isSolid) {
                vec3 boxMin = vec3(mapPos);
                vec3 boxMax = vec3(mapPos) + vec3(1.0, 0.875, 1.0);
                
                vec3 invDir = 1.0 / dir;
                vec3 t0 = (boxMin - voxelStart) * invDir;
                vec3 t1 = (boxMax - voxelStart) * invDir;
                
                vec3 tmin = min(t0, t1);
                vec3 tmax = max(t0, t1);
                
                float tNear = max(max(tmin.x, tmin.y), tmin.z);
                float tFar = min(min(tmax.x, tmax.y), tmax.z);
                
                if (tNear > tFar || tFar < 0.0) {
                    validHit = false; 
                } else if (tNear > 0.0) {
                    useSubNormal = true;
                    hitNormal = vec3(0.0);
                    if (tNear == tmin.x) hitNormal.x = -sign(dir.x);
                    else if (tNear == tmin.y) hitNormal.y = -sign(dir.y);
                    else hitNormal.z = -sign(dir.z);
                }
            }
            
            if (validHit) {
                if (!useSubNormal) {
                    hitNormal = vec3(mask) * -vec3(rayStep);
                    if (length(hitNormal) < 0.1) hitNormal = -dir; // For i==0
                }
                
                hitDist = distance(voxelStart, vec3(mapPos) + 0.5);
                return true;
            }
        }
        
        bool mx = sideDist.x <= sideDist.y && sideDist.x <= sideDist.z;
        bool my = sideDist.y <  sideDist.x && sideDist.y <= sideDist.z;
        bool mz = sideDist.z <  sideDist.x && sideDist.z <  sideDist.y;
        mask = bvec3(mx, my, mz);
        
        sideDist += vec3(mask) * deltaDist;
        mapPos += ivec3(vec3(mask)) * rayStep;
    }
    
    hitData = 0u;
    hitDist = 32.0;
    return false;
}

vec3 CalculatePTGI(vec3 playerPos, vec3 normal, float dither) {
    vec3 seed = vec3(gl_FragCoord.xy, dither * 100.0);
    
    vec3 accumulatedLight = vec3(0.0);
    vec3 throughput = vec3(1.0);
    
    vec3 currentPos = playerPos + normal * 0.1;
    vec3 currentNormal = normal;
    
    for (int bounce = 0; bounce < PTGI_BOUNCES; bounce++) {
        vec3 rayDir = CosineWeightedHemisphere(currentNormal, seed);
        seed.z += 1.618; // Decorrelate next bounce
        
        uint hitData;
        vec3 hitNormal;
        float hitDist;
        
        bool hit = TraceRayDDA(currentPos, rayDir, hitData, hitNormal, hitDist);
        
        if (hit) {
            uint r = 0u, g = 0u, b = 0u, emittance = 0u;
            bool isSubVoxelShape = (hitData & (1u << 31)) == 0u && ((hitData & (1u << 2)) != 0u || (hitData & (1u << 3)) != 0u);
            
            if (!isSubVoxelShape) {
                r = (hitData >> 26) & 31u;
                g = (hitData >> 21) & 31u;
                b = (hitData >> 16) & 31u;
                emittance = (hitData >> 8) & 255u;
            }
            
            vec3 hitColor = vec3(r, g, b) / 31.0;
            float emissionStrength = float(emittance);
            
            if (emissionStrength > 0.0) {
                // Surgically attenuate highly-distant Monte Carlo fireflies which statistically
                // poison the temporal accumulation buffer during camera translation.
                float fireflySuppression = 1.0 / (1.0 + (hitDist * hitDist) * 0.005);
                
                accumulatedLight += throughput * hitColor * (emissionStrength / 15.0) * 0.5 * fireflySuppression;
                break; // Stop effectively on light source
            } else {
                throughput *= hitColor * 0.75;
                
                // Prepare for the next bounce
                currentPos = currentPos + rayDir * hitDist + hitNormal * 0.05;
                currentNormal = hitNormal;
            }
        } else {
            #ifdef OVERWORLD
                float skyIntensity = max(rayDir.y, 0.0);
                float sunIntensity = max(dot(rayDir, lightVec), 0.0);
                vec3 skyEmission = ambientColor * skyIntensity + lightColor * max(pow(sunIntensity, 4.0), 0.0);
                
                // CRITICAL FIX: Only add sky emission if bounce > 0! 
                // Vanilla already handles direct daylight/skylight. By adding sky emission on bounce 0, 
                // we were washing out all colored bounces with overwhelming white ambient daylight!
                if (bounce > 0) {
                    accumulatedLight += throughput * skyEmission;
                }
            #endif
            break; // Ray escaped into the sky/void
        }
    }
    
    return accumulatedLight;
}

#endif // INCLUDE_PTGI_LIGHTING
