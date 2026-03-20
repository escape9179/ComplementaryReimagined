#ifndef INCLUDE_PTGI_VOXELIZATION
#define INCLUDE_PTGI_VOXELIZATION

const ivec3 ptgiVoxelVolumeSize = ivec3(128, 128, 128);

vec3 PlayerToPTGIVoxel(vec3 playerPos) {
    return playerPos + cameraPositionBestFract + 0.5 * vec3(ptgiVoxelVolumeSize);
}

bool CheckInsidePTGIVoxelVolume(vec3 voxelPos) {
    return all(greaterThanEqual(voxelPos, vec3(0.0))) && all(lessThan(voxelPos, vec3(ptgiVoxelVolumeSize)));
}

bool isComplexBlock(int mat) {
    // Treat all foliage, vines, tall grass, and non-full-block plants as complex sub-voxel geometries
    if ((mat >= 10004 && mat < 10008) || (mat >= 10012 && mat < 10024)) return true;
    
    return mat == 5004 || mat == 5016 || mat == 5020 || mat == 5028 || mat == 10005 || mat == 10033 || mat == 10035 || mat == 10081 || mat == 10083 || mat == 10085 || 
           mat == 10087 || mat == 10089 || mat == 10091 || mat == 10093 || mat == 10095 || mat == 10099 || mat == 10103 || mat == 10104 || mat == 10105 || mat == 10107 || 
           mat == 10109 || mat == 10111 || mat == 10113 || mat == 10115 || mat == 10153 || mat == 10155 || mat == 10156 || mat == 10157 || mat == 10159 || mat == 10165 || 
           mat == 10167 || mat == 10173 || mat == 10175 || mat == 10181 || mat == 10183 || mat == 10189 || mat == 10191 || mat == 10197 || mat == 10199 || mat == 10205 || 
           mat == 10207 || mat == 10213 || mat == 10215 || mat == 10221 || mat == 10223 || mat == 10241 || mat == 10243 || mat == 10245 || mat == 10247 || mat == 10257 || 
           mat == 10265 || mat == 10293 || mat == 10295 || mat == 10313 || mat == 10365 || mat == 10367 || mat == 10379 || mat == 10396 || mat == 10417 || mat == 10419 || 
           mat == 10421 || mat == 10423 || mat == 10429 || mat == 10431 || mat == 10441 || mat == 10443 || mat == 10447 || mat == 10448 || mat == 10456 || mat == 10473 || 
           mat == 10481 || mat == 10483 || mat == 10500 || mat == 10605 || mat == 10656 || mat == 10661 || mat == 10713 || mat == 10715 || mat == 10721 || mat == 10741 || 
           mat == 10757 || mat == 10759 || mat == 10761 || mat == 10763 || mat == 10769 || mat == 10773 || mat == 10793 || mat == 10797 || mat == 10801 || mat == 10805 || 
           mat == 10809 || mat == 10813 || mat == 10817 || mat == 10821 || mat == 10825 || mat == 10829 || mat == 10833 || mat == 10861 || mat == 10865 || mat == 10893 || 
           mat == 10897 || mat == 10929 || mat == 10931 || mat == 10937 || mat == 10941 || mat == 10988 || mat == 31001 || mat == 31003 || mat == 31005 || mat == 31007 || 
           mat == 31009 || mat == 31011 || mat == 31013 || mat == 31015 || mat == 31017 || mat == 31019 || mat == 31021 || mat == 31023 || mat == 31025 || mat == 31027 || 
           mat == 31029 || mat == 31031 || mat == 32012;
}

#if defined SHADOW
    layout(r32ui) restrict uniform uimage3D ptgi_voxel_img;

    int GetPTGIEmittance(int mat) {
        if (mat < 10000) return 0;
        
        // Basic Light Sources (matches standard Complementary material IDs)
        if (mat == 10068) return 15; // Lava
        if (mat == 10412) return 15; // Glowstone
        if (mat == 10448) return 15; // Sea Lantern
        if (mat == 10496) return 14; // Torch
        if (mat == 10560) return 15; // Lantern
        if (mat == 10528) return 10; // Soul Torch
        if (mat == 10564) return 10; // Soul Lantern
        if (mat == 10640) return 15; // Redstone Lamp:Lit
        if (mat == 10648) return 15; // Shroomlight
        if (mat == 10652) return 15; // Campfire:Lit
        if (mat == 10680) return 15; // Ochre Froglight
        if (mat == 10684) return 15; // Verdant Froglight
        if (mat == 10688) return 15; // Pearlescent Froglight
        if (mat == 10984) return 10; // Copper Torch
        if (mat == 10604) return 8;  // Redstone Torch:Lit

        return 0; // Default no emittance
    }

    #ifdef VERTEX_SHADER
        void UpdatePTGIVoxelMap(int mat, vec3 normal, vec3 position, vec4 color, bool isFullBlock) {
            // Exclude non-solids or transparent blocks if needed. 
            if (mat == 32000 || mat < 10000 || mat == 10881) return;
            
            bool emitsLight = GetPTGIEmittance(mat) > 0;
            if (!emitsLight && (!isFullBlock || isComplexBlock(mat))) return;

            vec3 viewPos = mat3(gl_ModelViewMatrix) * (gl_Vertex.xyz + at_midBlock.xyz / 64.0) + gl_ModelViewMatrix[3].xyz;
            vec3 scenePos = mat3(shadowModelViewInverse) * viewPos + shadowModelViewInverse[3].xyz;
            vec3 voxelPos = PlayerToPTGIVoxel(scenePos);

            if (CheckInsidePTGIVoxelVolume(voxelPos)) {
                // Encode data: 32 bit payload
                // Bit 31: Solid Flag
                // Bits 16-30: RGB (5 bits per channel)
                // Bits 8-15: Emittance Data (8 bits)
                uint r = uint(clamp(color.r, 0.0, 1.0) * 31.0);
                uint g = uint(clamp(color.g, 0.0, 1.0) * 31.0);
                uint b = uint(clamp(color.b, 0.0, 1.0) * 31.0);
                
                uint emittance = uint(GetPTGIEmittance(mat));
                
                uint encodedColor = (r << 26) | (g << 21) | (b << 16);
                uint encodedEmittance = (emittance << 8);
                
                bool isEtherealLight = (mat == 10496 || mat == 10528 || mat == 10560 || mat == 10564 || mat == 10652 || mat == 10984 || mat == 10604);
                bool isLavaMat = (mat == 10068);
                uint isSolid = (isEtherealLight || isLavaMat) ? 0u : (1u << 31);
                uint isLava = isLavaMat ? (1u << 0) : 0u;
                uint isTorch = isEtherealLight ? (1u << 1) : 0u;
                
                uint voxelData = isSolid | encodedColor | encodedEmittance | isLava | isTorch; 
                
                imageAtomicMax(ptgi_voxel_img, ivec3(voxelPos), voxelData);
            }
        }
    #endif

    #ifdef FRAGMENT_SHADER
        void UpdatePTGIVoxelMapFragment(int mat, vec3 scenePos, vec4 color, bool isEntity) {
            if (mat == 32000 || mat < 10000 || mat == 10881) return;
            
            // Exclude thin/stringy blocks (plants, vines, rails, carpets) from sub-voxelization
            // to prevent them from casting unnaturally large blocky PTGI shadows.
            if (mat == 10005 || mat == 10013 || mat == 10017 || mat == 10021 || mat == 10041 || 
                mat == 10489 || mat == 10544 || mat == 10629 || mat == 10632 || mat == 10669 || 
                mat == 10753 || mat == 10884 || mat == 10885) return;
            
            vec3 exactVoxelPos = PlayerToPTGIVoxel(scenePos);
            vec3 voxelPos = floor(exactVoxelPos);

            if (CheckInsidePTGIVoxelVolume(voxelPos)) {
                if (isEntity) {
                    vec3 localF = fract(exactVoxelPos);
                    uvec3 localPos = uvec3(clamp(localF * 15.999, 0.0, 15.0));
                    
                    uint oldVal = imageLoad(ptgi_voxel_img, ivec3(voxelPos)).r;
                    for (int i = 0; i < 8; i++) {
                        bool isSolidTerrain = (oldVal & (1u << 31)) != 0u;
                        bool isComplexBitmask = !isSolidTerrain && (oldVal & (1u << 3)) != 0u;
                        if (isSolidTerrain || isComplexBitmask) break; 
                        
                        uint minX = (oldVal >> 23) & 15u;
                        uint minY = (oldVal >> 19) & 15u;
                        uint minZ = (oldVal >> 15) & 15u;
                        uint maxX = (oldVal >> 11) & 15u;
                        uint maxY = (oldVal >> 7)  & 15u;
                        uint maxZ = (oldVal >> 3)  & 15u;
                        
                        if ((oldVal & (1u << 2)) == 0u) {
                            minX = 15u; minY = 15u; minZ = 15u;
                            maxX = 0u;  maxY = 0u;  maxZ = 0u;
                        }
                        
                        minX = min(minX, localPos.x);
                        minY = min(minY, localPos.y);
                        minZ = min(minZ, localPos.z);
                        maxX = max(maxX, localPos.x);
                        maxY = max(maxY, localPos.y);
                        maxZ = max(maxZ, localPos.z);
                        
                        uint newVal = (minX << 23) | (minY << 19) | (minZ << 15) | (maxX << 11) | (maxY << 7) | (maxZ << 3) | (1u << 2);
                        
                        uint actualVal = imageAtomicCompSwap(ptgi_voxel_img, ivec3(voxelPos), oldVal, newVal);
                        if (actualVal == oldVal) break;
                        oldVal = actualVal;
                    }
                } else {
                    vec3 localF = fract(exactVoxelPos);
                    uvec3 sub3 = uvec3(clamp(localF * 3.0, 0.0, 2.999));
                    uint bitIndex = 4u + sub3.x + sub3.y * 3u + sub3.z * 9u;
                    uint payload = (1u << 3) | (1u << bitIndex);
                    
                    uint currentData = imageLoad(ptgi_voxel_img, ivec3(voxelPos)).r;
                    
                    // Prevent sub-voxel fragments from bleeding their payload bits into adjacent solid blocks
                    if ((currentData & (1u << 31)) != 0u) return;
                    
                    if ((currentData & payload) != payload) {
                        imageAtomicOr(ptgi_voxel_img, ivec3(voxelPos), payload);
                    }
                }
            }
        }
    #endif
#endif

#endif // INCLUDE_PTGI_VOXELIZATION
