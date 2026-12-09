import osmnx as ox

def build_graph(output_path):
    print("Downloading Virginia Tech map...")

    # Virginia Tech Drillfield coordinates + 1500m radius
    vt_center = (37.2275, -80.4222)
    G = ox.graph.graph_from_point(
        vt_center,
        dist=1500,
        network_type="walk",
        simplify=True,
        retain_all=True,
    )

    ox.save_graphml(G, filepath="data/virginia_tech.graphml")
    print("Map downloaded)")