const mathml_ns = "http://www.w3.org/1998/Math/MathML"

"""
    mathml_to_nums(input)

Return the unique symbolic identifiers declared by MathML `<ci>` elements.

# Arguments

- `input`: A filename as an `AbstractString`, an XML document with a `root` property,
  or an XML element rooted in the MathML namespace.

# Returns

A `Vector{Symbolics.Num}` in first-occurrence order. Repeated `<ci>` values occur once.

# Examples

```jldoctest
julia> mathml_to_nums(parsexml("<math xmlns='http://www.w3.org/1998/Math/MathML'><ci>x</ci><ci>x</ci><ci>y</ci></math>"))
2-element Vector{Symbolics.Num}:
 x
 y
```
"""
function mathml_to_nums(input)
    node = _mathml_root(input)
    cis = findall("//x:ci", node, ["x" => mathml_ns])
    return unique(parse_ci.(cis))
end

"""
    extract_mathml(input)

Extract all MathML `<math>` elements from an XML document or element.

# Arguments

- `input`: A filename as an `AbstractString`, an XML document with a `root` property,
  or an XML element in a document that uses the MathML namespace.

# Returns

A vector of XML elements. Before extraction, `<eq>` nodes below `<piecewise>` are
renamed to `<equal>` so later parsing distinguishes equality predicates from
assignments.

# Examples

```jldoctest
julia> length(extract_mathml(parsexml("<root xmlns='http://www.w3.org/1998/Math/MathML'><math><cn>1</cn></math></root>")))
1
```
"""
function extract_mathml(input)
    node = _mathml_root(input)
    disambiguate_equality!(node)
    return findall("//x:math", node, ["x" => mathml_ns])
end

function _mathml_root(input)
    input isa AbstractString && return getproperty(readxml(input), :root)
    return hasproperty(input, :root) ? getproperty(input, :root) : input
end

"""
    @disambiguate_equality!

utility function to replace <eq> inside piecewise subtrees to
disambiguate from the assignment <eq>
"""
function disambiguate_equality!(node)
    nodes = findall("//x:piecewise//x:eq", node, ["x" => mathml_ns])
    for n in nodes
        setnodename!(n, "equal")
    end
    return
end

"""
    xml\"...\"

Parse an XML string literal into its root element at runtime.

# Arguments

- String literal: Well-formed XML whose root is returned as an `EzXML` element.

# Examples

```jldoctest
julia> xml\"<cn>2</cn>\".name
\"cn\"
```
"""
macro xml_str(s)
    return parsexml(s).root
end

"""
    MathML\"...\"

Parse a MathML string literal into its Symbolics representation.

# Arguments

- String literal: MathML XML supported by [`parse_str`](@ref).

# Examples

```jldoctest
julia> MathML\"<apply><plus/><cn>2</cn><cn>3</cn></apply>\"
5.0
```
"""
macro MathML_str(s)
    return MathML.parse_str(s)
end

function custom_root(x)
    length(x) == 1 && return sqrt(x...)
    degree, radicand = _root_operand.(x)
    degree_value = Symbolics.value(degree)
    if degree_value isa Number
        _check_root_degree(degree_value)
        isone(degree_value) && return radicand
        if degree_value isa Real && radicand isa Real
            degree_value == -1 && return inv(radicand)
            degree_value == 2 && return sqrt(_square_root_radicand(radicand))
        end
        Symbolics.value(radicand) isa Number && return _root_with_degree(radicand, degree)
    end
    if radicand isa Real && degree isa Real
        return _root_with_degree(radicand, degree)
    end
    r, i = reim(radicand)
    a, b = reim(_root_exponent(degree))
    return complex(_complex_power_component(real, r, i, a, b), _complex_power_component(imag, r, i, a, b))
end

function _root_operand(operand)
    value = Symbolics.value(operand)
    return value isa Number ? value : Symbolics.wrap(value)
end

_is_odd_degree(degree) = degree isa Real && isinteger(degree) && isodd(degree)
_root_magnitude(radicand) = abs(radicand)
_root_magnitude(radicand::Signed) = abs(widen(radicand))

# Generated sqrt uses NaNMath. Check the input while keeping sqrt visible to the solver.
function _square_root_radicand(radicand)
    radicand isa Real && radicand < 0 &&
        throw(DomainError(radicand, "square root requires a nonnegative real radicand"))
    return radicand
end
Symbolics.@register_symbolic _square_root_radicand(radicand)
Symbolics.@register_derivative _square_root_radicand(radicand) 1 Symbolics.unwrap(Num(1))
Symbolics.left_inverse(::typeof(_square_root_radicand)) = identity

function _root_with_degree(radicand, degree)
    exponent = _root_exponent(degree)
    if radicand isa Real && _is_odd_degree(degree)
        degree == 3 && return cbrt(radicand)
        return ifelse(signbit(radicand), -1, 1) * _root_magnitude(radicand)^exponent
    end
    return radicand^exponent
end

function _check_root_degree(degree)
    iszero(degree) && throw(DomainError(degree, "root degree must be nonzero"))
    return
end

function _root_exponent(degree)
    _check_root_degree(degree)
    return 1 / degree
end

function _root_exponent(degree::Complex{Num})
    r, i = reim(degree)
    return complex(_root_exponent_component(real, r, i), _root_exponent_component(imag, r, i))
end

function _root_derivative_base(radicand, degree)
    if radicand isa Real && degree isa Real
        _is_odd_degree(degree) && return _root_magnitude(radicand)
        exponent = _root_exponent(degree)
        if radicand < 0 && isfinite(exponent) && !isinteger(exponent)
            throw(DomainError(radicand, "negative real radicand requires an odd integer degree or an integer exponent"))
        end
    end
    return radicand
end

# Keep domain checks and the choice of real or complex power at evaluation time.
Symbolics.@register_symbolic _root_with_degree(radicand, degree)
Symbolics.@register_symbolic _root_exponent(degree)
Symbolics.@register_symbolic _root_derivative_base(radicand, degree)

# Reuse the numeric reciprocal so Symbolics cannot combine the divisions into degree^2.
Symbolics.@register_derivative _root_exponent(degree) 1 (-_root_exponent(degree) / degree)
Symbolics.@register_derivative _root_derivative_base(radicand, degree) 1 begin
    ifelse(radicand == _root_derivative_base(radicand, degree), 1, -1)
end
Symbolics.@register_derivative _root_derivative_base(radicand, degree) 2 Symbolics.unwrap(Num(0))
Symbolics.@register_derivative _root_with_degree(radicand, degree) 1 begin
    # Using the lower power directly avoids overflowing or underflowing the root first.
    exponent = _root_exponent(degree)
    exponent * _root_derivative_base(radicand, degree)^(exponent - 1)
end
Symbolics.@register_derivative _root_with_degree(radicand, degree) 2 begin
    log_radicand = log(ifelse(radicand == 0, 1.0, radicand))
    -_root_with_degree(radicand, degree) * log_radicand * _root_exponent(degree) / degree
end

# Symbolics differentiates the real and imaginary outputs as scalar operations.
function _complex_power_component(component, r, i, a, b)
    return component(complex(r, i)^complex(a, b))
end
Symbolics.@register_symbolic _complex_power_component(component::Function, r, i, a, b)

function _scaled_power_component(component, r, i, a, b, scale_real, scale_imag)
    power_real = _complex_power_component(real, r, i, a, b)
    power_imag = _complex_power_component(imag, r, i, a, b)
    return Symbolics.value(component) === real ?
        scale_real * power_real - scale_imag * power_imag :
        scale_real * power_imag + scale_imag * power_real
end

_root_exponent_component(component, r, i) = component(_root_exponent(complex(r, i)))
Symbolics.@register_symbolic _root_exponent_component(component::Function, r, i)
Symbolics.@register_derivative _root_exponent_component(component, r, i) 2 begin
    _scaled_power_component(component, r, i, -2.0, 0, -1, 0)
end
Symbolics.@register_derivative _root_exponent_component(component, r, i) 3 begin
    _scaled_power_component(component, r, i, -2.0, 0, 0, -1)
end

function _log_radius(r, i)
    radius = hypot(r, i)
    return log(ifelse(radius == 0, 1, radius))
end

Symbolics.@register_derivative _complex_power_component(component, r, i, a, b) 2 begin
    _scaled_power_component(component, r, i, a - 1, b, a, b)
end
Symbolics.@register_derivative _complex_power_component(component, r, i, a, b) 3 begin
    _scaled_power_component(component, r, i, a - 1, b, -b, a)
end
Symbolics.@register_derivative _complex_power_component(component, r, i, a, b) 4 begin
    _scaled_power_component(component, r, i, a, b, _log_radius(r, i), atan(i, r))
end
Symbolics.@register_derivative _complex_power_component(component, r, i, a, b) 5 begin
    _scaled_power_component(component, r, i, a, b, -atan(i, r), _log_radius(r, i))
end

"ensure theres only one independent variable, returns false if more than one iv"
function check_ivs(node)
    x = findall("//x:bvar", node, ["x" => MathML.mathml_ns])
    return all(y -> y.content == x[1].content, x)
end

# conditional and rounding hacks
H(x) = ifelse(x >= 0, one(x), zero(x))
const ϵ = eps(Float64)
frac(x) = 0.5 - atan(cot(π * x)) / π
function heaviside_or(x)
    return length(x) == 1 ? x[1] : x[1] + heaviside_or(x[2:end]) - x[1] * heaviside_or(x[2:end])
end
