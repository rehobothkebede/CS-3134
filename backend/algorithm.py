import math
import networkx as nx

def estimation(G, node1, node2):
    # Calculate straight-line distance between two graph nodes in meters.
    lat1 = math.radians(G.nodes[node1]["y"])
    lon1 = math.radians(G.nodes[node1]["x"])
    lat2 = math.radians(G.nodes[node2]["y"])
    lon2 = math.radians(G.nodes[node2]["x"])

    new_lat = lat2 - lat1
    new_lon = lon2 - lon1

    a = (
        math.sin(new_lat / 2) ** 2
        + math.cos(lat1)
        * math.cos(lat2)
        * math.sin(new_lon / 2) ** 2
    )

    return 2 * 6371000 * math.asin(math.sqrt(a))

def astar(G, start_node, goal_node):
    try:
        path = nx.astar_path(
            G,
            start_node,
            goal_node,
            heuristic=lambda n1, n2: estimation(G, n1, n2),
            weight="length"
        )

        distance = nx.path_weight(G, path, weight="length")

        print("Route found!")
        print(f"Total distance: {distance:.2f} meters")
        print(f"Nodes in route: {len(path)}")

        return path
   
    # Check if path is found or if starting point is found
    except nx.NetworkXNoPath:
        print("No walking path found")
        return None
    
    except nx.NodeNotFound:
        print("Starting point not found")
        return None