@doc raw"""
    RotatedEllipsoid(cx, cy, cz, rx, ry, rz, phi, theta, psi, intensity)

Ellipsoid rotated around its center. The points P = (x, y, z) inside it satisfy
    ``(R^{-1} (P - C))^T D (R^{-1} (P - C)) \leq 1``
where C is the center, D is the diagonal matrix of the inverse squared radii, and
``R = R_z(\phi) R_y(\theta) R_x(\psi)`` is the rotation matrix. The ellipsoid is turned around the x axis first, then
around the y axis and the z axis. The axes of rotation are fixed, and positive angles are counterclockwise when looking
against the direction of the axis.

# Fields
- `cx`, `cy`, `cz`: Coordinates of the center
- `rx`, `ry`, `rz`: Radii along the x, y and z axis before the rotation
- `phi`, `theta`, `psi`: Rotation angles around the z, y and x axis, in radians
- `intensity`: Intensity of the shape. A number replaces the voxels inside the shape, see [`draw!`](@ref) for
  other modes.
"""
struct RotatedEllipsoid{T, T2} <: Shape
    cx::T
    cy::T
    cz::T
    rx::T
    ry::T
    rz::T
    phi::T
    theta::T
    psi::T
    intensity::T2
    # Which axis of the unrotated coordinate system each axis is, see `rotate_coronal` and `rotate_sagittal`
    axis_order::NTuple{3, Int}
    RotatedEllipsoid{T, T2}(cx, cy, cz, rx, ry, rz, phi, theta, psi, intensity, axis_order = (1, 2, 3)) where {T, T2} =
        new{T, T2}(cx, cy, cz, rx, ry, rz, phi, theta, psi, intensity, axis_order)
end

RotatedEllipsoid(cx, cy, cz, rx, ry, rz, phi, theta, psi, intensity) =
    RotatedEllipsoid{common_type(cx, cy, cz, rx, ry, rz, phi, theta, psi), typeof(intensity)}(
    cx, cy, cz, rx, ry, rz, phi, theta, psi, intensity
)

# The ellipsoid with its axes in the order `p`
function permute_axes(s::RotatedEllipsoid{T, T2}, p::NTuple{3, Int}) where {T, T2}
    center = (s.cx, s.cy, s.cz)
    return RotatedEllipsoid{T, T2}(
        map(i -> center[i], p)..., s.rx, s.ry, s.rz, s.phi, s.theta, s.psi, s.intensity, map(i -> s.axis_order[i], p)
    )
end

rotate_coronal(s::RotatedEllipsoid) = permute_axes(s, (1, 3, 2))
rotate_sagittal(s::RotatedEllipsoid) = permute_axes(s, (2, 3, 1))

function get_rotation_matrix(phi, theta, psi, axis_order)
    # R = Rz(phi) * Ry(theta) * Rx(psi)
    c1, s1 = cos(phi), sin(phi)
    c2, s2 = cos(theta), sin(theta)
    c3, s3 = cos(psi), sin(psi)

    # R matrix elements
    r11 = c1 * c2
    r12 = c1 * s2 * s3 - s1 * c3
    r13 = c1 * s2 * c3 + s1 * s3
    r21 = s1 * c2
    r22 = s1 * s2 * s3 + c1 * c3
    r23 = s1 * s2 * c3 - c1 * s3
    r31 = -s2
    r32 = c2 * s3
    r33 = c2 * c3

    rows = ((r11, r12, r13), (r21, r22, r23), (r31, r32, r33))
    a, b, c = axis_order
    return (rows[a]..., rows[b]..., rows[c]...)
end

function draw!(
        phantom::AbstractArray{T, 3}, ax_x::AbstractVector, ax_y::AbstractVector, ax_z::AbstractVector,
        se::RotatedEllipsoid
    ) where {T}
    check_axes(phantom, ax_x, ax_y, ax_z)
    cx, cy, cz = se.cx, se.cy, se.cz
    rx, ry, rz = se.rx, se.ry, se.rz
    phi, theta, psi = se.phi, se.theta, se.psi
    intensity = se.intensity

    # Compute bounding box using the property: rx_bbox = sqrt((R * D_inv * R^T)_11)
    # where D_inv = diag(rx^2, ry^2, rz^2)
    R = get_rotation_matrix(phi, theta, psi, se.axis_order)
    r11, r12, r13, r21, r22, r23, r31, r32, r33 = R

    rx2, ry2, rz2 = rx^2, ry^2, rz^2

    # Bounding box radii
    brx = sqrt(r11^2 * rx2 + r12^2 * ry2 + r13^2 * rz2)
    bry = sqrt(r21^2 * rx2 + r22^2 * ry2 + r23^2 * rz2)
    brz = sqrt(r31^2 * rx2 + r32^2 * ry2 + r33^2 * rz2)

    is = idx_range(ax_x, cx, brx)
    js = idx_range(ax_y, cy, bry)
    ks = idx_range(ax_z, cz, brz)

    if isempty(is) || isempty(js) || isempty(ks)
        return
    end

    inv_rx2 = 1.0 / rx2
    inv_ry2 = 1.0 / ry2
    inv_rz2 = 1.0 / rz2

    # Rotation matrix from global to local is R^T
    # P_local = R^T * (P_global - C)
    # x_loc = r11*(x-cx) + r21*(y-cy) + r31*(z-cz)
    # y_loc = r12*(x-cx) + r22*(y-cy) + r32*(z-cz)
    # z_loc = r13*(x-cx) + r23*(y-cy) + r33*(z-cz)

    @inbounds for k in ks
        dz = ax_z[k] - cz
        # Precompute terms depending only on z
        t1z = r31 * dz
        t2z = r32 * dz
        t3z = r33 * dz
        for j in js
            dy = ax_y[j] - cy
            # Precompute terms depending on y and z
            t1yz = r21 * dy + t1z
            t2yz = r22 * dy + t2z
            t3yz = r23 * dy + t3z
            for i in is
                dx = ax_x[i] - cx

                x_loc = r11 * dx + t1yz
                y_loc = r12 * dx + t2yz
                z_loc = r13 * dx + t3yz

                if (x_loc^2 * inv_rx2 + y_loc^2 * inv_ry2 + z_loc^2 * inv_rz2) <= 1.0
                    draw_pixel!(phantom, intensity, i, j, k)
                end
            end
        end
    end
    return
end

function draw!(
        phantom::AbstractArray{T, 2}, ax_x::AbstractVector, ax_y::AbstractVector, ax_z::Real,
        se::RotatedEllipsoid
    ) where {T}
    check_axes(phantom, ax_x, ax_y)
    cx, cy, cz = se.cx, se.cy, se.cz
    rx, ry, rz = se.rx, se.ry, se.rz
    phi, theta, psi = se.phi, se.theta, se.psi
    intensity = se.intensity

    R = get_rotation_matrix(phi, theta, psi, se.axis_order)
    r11, r12, r13, r21, r22, r23, r31, r32, r33 = R
    rx2, ry2, rz2 = rx^2, ry^2, rz^2

    brx = sqrt(r11^2 * rx2 + r12^2 * ry2 + r13^2 * rz2)
    bry = sqrt(r21^2 * rx2 + r22^2 * ry2 + r23^2 * rz2)
    brz = sqrt(r31^2 * rx2 + r32^2 * ry2 + r33^2 * rz2)

    if abs(ax_z - cz) > brz
        return
    end

    is = idx_range(ax_x, cx, brx)
    js = idx_range(ax_y, cy, bry)

    if isempty(is) || isempty(js)
        return
    end

    inv_rx2 = 1.0 / rx2
    inv_ry2 = 1.0 / ry2
    inv_rz2 = 1.0 / rz2

    dz = ax_z - cz
    t1z = r31 * dz
    t2z = r32 * dz
    t3z = r33 * dz

    @inbounds for j in js
        dy = ax_y[j] - cy
        t1yz = r21 * dy + t1z
        t2yz = r22 * dy + t2z
        t3yz = r23 * dy + t3z
        for i in is
            dx = ax_x[i] - cx

            x_loc = r11 * dx + t1yz
            y_loc = r12 * dx + t2yz
            z_loc = r13 * dx + t3yz

            if (x_loc^2 * inv_rx2 + y_loc^2 * inv_ry2 + z_loc^2 * inv_rz2) <= 1.0
                draw_pixel!(phantom, intensity, i, j)
            end
        end
    end
    return
end
