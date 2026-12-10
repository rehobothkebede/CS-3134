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

def astar(G, start, goal):
    # Set of vertices that need to be explored
    open_list = [start]
    # Set of vertices that have already been explored
    visited = set()
    # Vertices that are being used to reconstruct the shortest path
    came_from = {start: None}
    # Cost from start to a vertex
    g_score = {start: 0}

    # Run while there are still vertices to explore
    while open_list:
        # We select the vertex with the lowest estimated cost of an edge 
        # passing through the vertex. This acts as a priority queue,
        # where the vertex with the lowest cost is explored first.
        current = min(
            open_list,
            key=lambda n: g_score[n] + estimation(G, n, goal)
        )

        # Remove the current vertex from the set because it's being explored
        open_list.remove(current)

        # Check if we have reached the destination vertex 
        if current == goal:
            # If so, we reconstrucct the path back to the starting vertex
            path = []

            while current is not None:
                path.append(current)
                current = came_from[current]

            return path[::-1]

        # Add the current vertex to the set of explored vertices
        visited.add(current)

        # Use NetworkX library to get the adjacent vertices of the current vertex
        for neighbor in G.neighbors(current):

            if neighbor in visited:
                continue
            
            # Calculate the actual cost of the starting vertex to the current vertex
            g = g_score[current] + G.edges[current, neighbor]["length"]

            # Check if the newly calculate g_socre is less the previously
            # calculated g_score
            if g < g_score.get(neighbor, float("inf")):

                # If so, we update the information
                g_score[neighbor] = g
                came_from[neighbor] = current

                # Then we add the adjacent vertex to the list to explore
                if neighbor not in open_list:
                    open_list.append(neighbor)

    return None