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
    radicand_value = Symbolics.value(radicand)
    if degree_value isa Number
        isone(degree_value) && return radicand
        if degree_value isa Real && radicand isa Real
            degree_value == -1 && return inv(radicand)
            degree_value == 2 && return sqrt(_nonnegative_or_nan(radicand))
        end
        radicand_value isa Number && return _root_with_degree(radicand, degree)
    end
    if radicand isa Real && degree isa Real
        # Keep a solvable power for positive constants that cannot mask a NaN exponent.
        if radicand_value isa Real && 0 < radicand_value < Inf && !isone(radicand_value)
            return radicand^_root_exponent(degree)
        end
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

# Match generated sqrt and log during eager evaluation and constant folding.
_nonnegative_or_nan(x) = x isa Real && x < 0 ? NaN : x
Symbolics.@register_symbolic _nonnegative_or_nan(x)
Symbolics.@register_derivative _nonnegative_or_nan(x) 1 Symbolics.unwrap(Num(1))
Symbolics.left_inverse(::typeof(_nonnegative_or_nan)) = identity

_root_nan(radicand, exponent) = radicand isa Complex || exponent isa Complex ? complex(NaN, NaN) : NaN
_outside_real_power(radicand, exponent) =
    radicand isa Real && exponent isa Real && radicand < 0 && !isinteger(exponent)

function _root_power(radicand, exponent)
    if isnan(exponent) || _outside_real_power(radicand, exponent)
        return _root_nan(radicand, exponent)
    end
    return radicand^exponent
end

function _root_with_degree(radicand, degree)
    exponent = _root_exponent(degree)
    if radicand isa Real && _is_odd_degree(degree)
        degree == 3 && return cbrt(radicand)
        return ifelse(signbit(radicand), -1, 1) * _root_magnitude(radicand)^exponent
    end
    return _root_power(radicand, exponent)
end

function _root_exponent(degree)
    return iszero(degree) ? _root_nan(degree, degree) : 1 / degree
end

function _root_exponent(degree::Complex{Num})
    r, i = reim(degree)
    return complex(_root_exponent_component(real, r, i), _root_exponent_component(imag, r, i))
end

function _root_derivative_base(radicand, degree)
    radicand isa Real && _is_odd_degree(degree) && return _root_magnitude(radicand)
    _outside_real_power(radicand, _root_exponent(degree)) && return NaN
    return radicand
end

function _scaled_root_power(base, exponent, scale)
    power = _root_power(base, exponent)
    if power isa Real && scale isa Real && isinf(power) && isfinite(scale) && 0 < base < Inf
        return copysign(exp(log(abs(scale)) + exponent * log(base)), scale)
    end
    return scale * power
end

# Choose real or complex power once the numeric inputs are available.
Symbolics.@register_symbolic _root_with_degree(radicand, degree)
Symbolics.@register_symbolic _root_exponent(degree)
Symbolics.@register_symbolic _root_derivative_base(radicand, degree)
Symbolics.@register_symbolic _scaled_root_power(base, exponent, scale)
Symbolics.left_inverse(::typeof(_root_exponent)) = inv

# Reuse the numeric reciprocal so Symbolics cannot combine the divisions into degree^2.
Symbolics.@register_derivative _root_exponent(degree) 1 (-_root_exponent(degree) / degree)
Symbolics.@register_derivative _root_derivative_base(radicand, degree) 1 begin
    ifelse(radicand == _root_derivative_base(radicand, degree), 1, -1)
end
Symbolics.@register_derivative _root_derivative_base(radicand, degree) 2 Symbolics.unwrap(Num(0))
Symbolics.@register_derivative _scaled_root_power(base, exponent, scale) 1 begin
    _scaled_root_power(base, exponent - 1, scale * exponent)
end
Symbolics.@register_derivative _scaled_root_power(base, exponent, scale) 2 begin
    _scaled_root_power(base, exponent, scale * log(_nonnegative_or_nan(base)))
end
Symbolics.@register_derivative _scaled_root_power(base, exponent, scale) 3 _scaled_root_power(base, exponent, 1)

Symbolics.@register_derivative _root_with_degree(radicand, degree) 1 begin
    exponent = _root_exponent(degree)
    _scaled_root_power(_root_derivative_base(radicand, degree), exponent - 1, exponent)
end
Symbolics.@register_derivative _root_with_degree(radicand, degree) 2 begin
    log_radicand = log(_nonnegative_or_nan(ifelse(radicand == 0, 1.0, radicand)))
    -_root_with_degree(radicand, degree) * log_radicand * _root_exponent(degree) / degree
end

# Symbolics differentiates the real and imaginary outputs as scalar operations.
# A symbolic real operand may supply a complex number at evaluation time.
_root_complex(r::Real, i::Real) = complex(r, i)
_root_complex(r, i) = complex(r + im * i)

function _complex_power_component(component, r, i, a, b)
    return component(_root_power(_root_complex(r, i), _root_complex(a, b)))
end
Symbolics.@register_symbolic _complex_power_component(component::Function, r, i, a, b)

function _scaled_power_component(component, r, i, a, b, scale_real, scale_imag)
    power_real = _complex_power_component(real, r, i, a, b)
    power_imag = _complex_power_component(imag, r, i, a, b)
    return Symbolics.value(component) === real ?
        scale_real * power_real - scale_imag * power_imag :
        scale_real * power_imag + scale_imag * power_real
end

_root_exponent_component(component, r, i) = component(_root_exponent(_root_complex(r, i)))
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
