.pragma library

// Hover intent ("safe triangle"): is the move from `from` to `to` inside the triangle from `from` to
// the target edge a-b, i.e. heading for the target rather than away along the trigger?
function towards(from, to, a, b) {
    if (from.x === to.x && from.y === to.y)
        return false;
    // Same sign of the cross product on all three sides means `to` is inside
    const cross = (p, q) => (q.x - p.x) * (to.y - p.y) - (q.y - p.y) * (to.x - p.x);
    const d1 = cross(from, a);
    const d2 = cross(a, b);
    const d3 = cross(b, from);
    return (d1 >= 0 && d2 >= 0 && d3 >= 0) || (d1 <= 0 && d2 <= 0 && d3 <= 0);
}
