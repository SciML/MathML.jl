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
    seen = Set{Symbol}()
    nums = Num[]
    for ci in cis
        c = Symbol(string(strip(ci.content)))
        if !(c in seen)
            push!(seen, c)
            push!(nums, (@variables $c)[1])
        end
    end
    return nums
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

# `<root/>` takes an optional `<degree>`, the index of the root: `x[1]` is the
# degree and `x[2]` the radicand.
function custom_root(x)
    return length(x) == 1 ? sqrt(x...) : _nth_root(x[1], x[2])
end

# Real n-th root; a negative radicand has a real root for odd integral degrees.
# Degrees that are not plain reals (e.g. dual numbers) keep their own type so that
# derivatives with respect to the degree propagate.
const _PlainReal = Union{Integer, Rational, AbstractFloat}

function _nth_root(degree::Real, radicand::Real)
    iszero(degree) && throw(DomainError(degree, "the degree of a root must be nonzero"))
    degree isa _PlainReal || return radicand^inv(degree)
    T = float(typeof(radicand))
    degree isa BigFloat && (T = promote_type(T, BigFloat))
    degree == 3 && return cbrt(convert(T, radicand))
    index = degree isa BigFloat ? inv(degree) : inv(oftype(float(radicand), degree))
    if radicand < 0 && isfinite(degree) && isinteger(degree) &&
            (degree isa AbstractFloat ? abs(degree) < maxintfloat(degree) : true) &&
            isodd(Integer(degree))
        return -(abs(float(radicand))^index)
    end
    return radicand^index
end
function _nth_root(degree::Number, radicand::Number)
    iszero(degree) && throw(DomainError(degree, "the degree of a root must be nonzero"))
    return radicand^inv(degree)
end

Symbolics.@register_symbolic _nth_root(degree, radicand)
Symbolics.@register_derivative _nth_root(degree, radicand) 1 -_nth_root(degree, radicand) *
    log(radicand) / (degree^2)
Symbolics.@register_derivative _nth_root(degree, radicand) 2 inv(degree) /
    (_nth_root(degree, radicand)^(degree - 1))

# conditional and rounding hacks
H(x) = ifelse(x >= 0, one(x), zero(x))
const ϵ = eps(Float64)
frac(x) = 0.5 - atan(cot(π * x)) / π
function heaviside_or(x)
    acc = x[end]
    for i in (length(x) - 1):-1:1
        xi = x[i]
        acc = xi + acc - xi * acc
    end
    return acc
end
