import re

# Categories of complex blocks
complex_keywords = [
    'fence', 'wall', 'slab', 'stairs', 'trapdoor', 'door', 'pane', 'bars', 'chain',
    'lantern', 'torch', 'campfire', 'bell', 'conduit', 'ladder', 'scaffolding', 
    'pressure_plate', 'button', 'shelf', 'end_rod', 'lightning_rod', 'grate'
]

complex_ids = set()

with open('C:/Users/tr3lo/Documents/antigravity projects/complementary_ptgi/ComplementaryReimagined/shaders/block.properties', 'r') as f:
    for line in f:
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        
        match = re.match(r'^block\.(\d+)=(.*)', line)
        if match:
            block_id = int(match.group(1))
            blocks = match.group(2)
            
            # Check if any of the blocks in this line match our complex keywords
            for block in blocks.split():
                # Remove variants
                block_name = block.split(':')[0]
                if any(kw in block_name for kw in complex_keywords):
                    # Exclude light-emitting blocks: Torches, Lanterns, Campfires
                    if block_id not in {10496, 10528, 10560, 10564, 10604, 10652, 10984}:
                        complex_ids.add(block_id)
                    break

glsl_code = "bool isComplexBlock(int mat) {\n"
glsl_code += "    return "

conditions = []
for cid in sorted(complex_ids):
    conditions.append(f"mat == {cid}")

# Group by 10 per line for readability
for i in range(0, len(conditions), 10):
    line_conds = " || ".join(conditions[i:i+10])
    if i + 10 < len(conditions):
        glsl_code += f"{line_conds} || \n           "
    else:
        glsl_code += f"{line_conds};\n"

glsl_code += "}\n"

with open('C:/Users/tr3lo/Documents/antigravity projects/complementary_ptgi/ComplementaryReimagined/shaders/complex_blocks.txt', 'w') as f:
    f.write(glsl_code)

print("Generated isComplexBlock function!")
