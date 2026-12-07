import heapq
import math
import itertools

def estimation(G, node1, node2):
    # Calculate straight-line distance between two graph nodes in meters.
    lat1 = math.radians(G.nodes[node1]["y"])
    lon1 = math.radians(G.nodes[node1]["x"])
    lat2 = math.radians(G.nodes[node2]["y"])
    lon2 = math.radians(G.nodes[node2]["x"])

    R = 6371000

    dlat = lat2 - lat1
    dlon = lon2 - lon1

    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(lat1)
        * math.cos(lat2)
        * math.sin(dlon / 2) ** 2
    )

    return 2 * R * math.atan2(
        math.sqrt(a),
        math.sqrt(1 - a)
    )

def astar(G, start_node, goal_node):
    # Priority queue
    counter = itertools.count()

    open_set = []

    heapq.heappush(
        open_set,
        (0, next(counter), start_node)
    )

    # Actual cost from start to each node
    g_score = {
        start_node: 0
    }

    # Previous node in the optimal path
    came_from = {}

    # Track expanded nodes
    closed_set = set()

    while open_set:

        # Get node with lowest estimated total cost
        current_f, _, current = heapq.heappop(open_set)

        # Ignore outdated queue entries
        expected_f = (
            g_score[current]
            + estimation(G, current, goal_node)
        )

        if current_f > expected_f:
            continue

        # Destination reached
        if current == goal_node:

            path = [current]

            while current in came_from:
                current = came_from[current]
                path.append(current)

            path.reverse()

            print("Route found!")
            print(f"Total distance: {g_score[goal_node]:.2f} meters")
            print(f"Nodes in route: {len(path)}")

            return path

        if current in closed_set:
            continue

        closed_set.add(current)

        # Explore connected road nodes
        for neighbor in G.successors(current):

            edge_data = G.get_edge_data(
                current,
                neighbor
            )

            # Select shortest parallel edge
            distance = min(
                data["length"]
                for data in edge_data.values()
            )

            tentative_g = (
                g_score[current] + distance
            )

            if tentative_g < g_score.get(
                neighbor,
                float("inf")
            ):

                came_from[neighbor] = current

                g_score[neighbor] = tentative_g

                # Allow reopening if a better path is found
                closed_set.discard(neighbor)

                h = estimation(
                    G,
                    neighbor,
                    goal_node
                )

                f = tentative_g + h

                heapq.heappush(
                    open_set,
                    (
                        f,
                        next(counter),
                        neighbor
                    )
                )
    print("No route found.")
    return None