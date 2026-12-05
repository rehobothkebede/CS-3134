from pathlib import Path
import osmnx as ox
import networkx as nx


def load_map(map_path):
    path = Path(map_path)
    if not path.exists():
        raise FileNotFoundError(
            f"Map file not found at: {path.resolve()}\n"
            f"Current working directory is: {Path.cwd()}"
        )

    G = ox.io.load_graphml(path)

    if len(G.nodes) == 0:
        raise ValueError("The map graph is empty.")

    print("Offline map loaded successfully!")
    print(f"Number of nodes: {len(G.nodes)}")
    print(f"Number of edges: {len(G.edges)}")

    return G


if __name__ == "__main__":
    script_dir = Path(__file__).resolve().parent

    # Checks <script_folder>/data/virginia_tech.graphml first,
    # then checks one folder up (<parent_folder>/data/virginia_tech.graphml)
    candidates = [
        script_dir / "data" / "virginia_tech.graphml",
        script_dir.parent / "data" / "virginia_tech.graphml",
    ]
    map_path = next((p for p in candidates if p.exists()), candidates[0])

    G = load_map(map_path)
