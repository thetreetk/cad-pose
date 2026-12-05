"""Small vector helpers (mm, unit vectors as 3-lists)."""

import math


def sub(a, b):
    return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]


def add(a, b):
    return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]


def mul(a, s):
    return [a[0] * s, a[1] * s, a[2] * s]


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def norm(a):
    return math.sqrt(dot(a, a))


def unit(a):
    n = norm(a)
    if n == 0:
        raise ValueError("zero vector")
    return mul(a, 1.0 / n)


def parallel(a, b, tol=1e-3):
    return abs(abs(dot(unit(a), unit(b))) - 1.0) < tol


def line_distance(p, origin, axis):
    """Distance from point p to the line through origin along unit axis."""
    d = sub(p, origin)
    return norm(sub(d, mul(axis, dot(d, axis))))


# 4x4 row-major transforms as nested lists
def identity():
    return [[1.0 if i == j else 0.0 for j in range(4)] for i in range(4)]


def matmul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def apply(m, p):
    return [m[i][0] * p[0] + m[i][1] * p[1] + m[i][2] * p[2] + m[i][3] for i in range(3)]


def apply_dir(m, v):
    return [m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2] for i in range(3)]


def rotation_between(a, b):
    """Rotation matrix (4x4) turning unit vector a onto unit vector b."""
    a, b = unit(a), unit(b)
    c = dot(a, b)
    if c > 1 - 1e-12:
        return identity()
    if c < -1 + 1e-12:
        # 180 degrees about any axis perpendicular to a
        helper = [1.0, 0.0, 0.0] if abs(a[0]) < 0.9 else [0.0, 1.0, 0.0]
        k = unit(cross(a, helper))
        return axis_angle(k, math.pi)
    k = unit(cross(a, b))
    return axis_angle(k, math.acos(max(-1.0, min(1.0, c))))


def axis_angle(k, ang):
    x, y, z = k
    c, s, t = math.cos(ang), math.sin(ang), 1 - math.cos(ang)
    return [
        [t * x * x + c, t * x * y - s * z, t * x * z + s * y, 0.0],
        [t * x * y + s * z, t * y * y + c, t * y * z - s * x, 0.0],
        [t * x * z - s * y, t * y * z + s * x, t * z * z + c, 0.0],
        [0.0, 0.0, 0.0, 1.0],
    ]


def translation(v):
    m = identity()
    m[0][3], m[1][3], m[2][3] = v
    return m
