using MathML, EzXML, Symbolics, SpecialFunctions, Test
using Symbolics: variable
# these tests mimic the README examples
fn = "data/math.xml"
doc = readxml(fn)
num = MathML.parse_node(doc.root)
@variables compartment k1 S1
true_num = prod([compartment, k1, S1])
@test isequal(num, [true_num])

fn = "data/eq.xml"
doc = readxml(fn)
eqs = MathML.parse_node(doc.root)
@variables T I Par_94 Par_90
true_eqs = [
    T ~ Par_94,
    I ~ Par_90,
]
@test isequal(eqs, true_eqs)

@variables w x y z a b t

str = "<apply><compose/><ci>x</ci><ci>y</ci><ci>z</ci></apply>"
@test isequal(MathML.parse_str(str), x ∘ y ∘ z)

str = """<cn type="rational">22<sep/>7</cn>"""
@test isequal(MathML.parse_str(str), 22 // 7)

str = """<cn type="e-notation">5<sep/>2</cn>"""
@test isequal(MathML.parse_str(str), 500)

str = """<cn type="complex-polar"> 2 <sep/> 3.1415 </cn>"""
@test isapprox(MathML.parse_str(str), Complex(-2, 0), atol = 1.0e-3)

str = """<cn type="complex-cartesian"> 12.3 <sep/> 5 </cn>"""
@test isequal(MathML.parse_str(str), Complex(12.3, 5))

# heaviside and nesting test
str = """
<piecewise>
  <piece>
    <apply><minus/><ci>x</ci></apply>
    <apply><lt/><ci>x</ci><cn>0</cn></apply>
  </piece>
  <piece>
    <cn>0</cn>
    <apply><eq/><ci>x</ci><cn>0</cn></apply>
  </piece>
  <piece>
    <ci>x</ci>
    <apply><gt/><ci>x</ci><cn>0</cn></apply>
  </piece>
</piecewise>
"""
# MathML.parse_str(str) # no <otherwise>

str = """
<piecewise>
<piece>
  <apply>
      <divide/>
      <apply>
        <times/>
        <ci>x</ci>
        <apply>
            <plus/>
            <ci>y</ci>
            <apply>
              <times/>
              <ci>z</ci>
              <ci>a</ci>
            </apply>
        </apply>
      </apply>
      <apply>
        <minus/>
        <cn>1</cn>
        <apply>
            <times/>
            <ci>z</ci>
            <ci>b</ci>
        </apply>
      </apply>
  </apply>
  <apply>
      <leq/>
      <ci>t</ci>
      <cn>1</cn>
  </apply>
</piece>
<otherwise>
  <apply>
      <times/>
      <ci>x</ci>
      <ci>y</ci>
  </apply>
</otherwise>
</piecewise>
"""
@test isequal(
    MathML.parse_str(str),
    ifelse(
        ifelse(1.0 - t >= 0, 1, 0) > 0.5,
        x * (y + a * z) * ((1.0 - (b * z))^-1),
        x * y
    )
)

# factorial
str = "<apply><factorial/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), SpecialFunctions.gamma(1 + x))

str = "<apply><factorial/><cn>5</cn></apply>"
@test MathML.parse_str(str) == 120

# root: the <degree> is the index of the root, not an exponent
str = """
<apply><root/>
  <degree><ci type="integer">y</ci></degree>
  <ci>x</ci>
</apply>
"""
@test Symbolics.value(substitute(MathML.parse_str(str), Dict(x => 8.0, y => 3.0); fold = Val(true))) ≈ 2.0

str = "<apply><root/><degree><cn>3</cn></degree><ci>x</ci></apply>"
@test Symbolics.value(substitute(MathML.parse_str(str), Dict(x => 8.0); fold = Val(true))) ≈ 2.0

str = "<apply><root/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), sqrt(x))

@testset "Root domains" begin
    @test MathML.parse_str("<apply><root/><degree><cn>3</cn></degree><cn>-1</cn></apply>") == -1.0
    cube = "<apply><root/><degree><cn>3</cn></degree><cn>-8</cn></apply>"
    @test MathML.parse_str(cube) ≈ -2.0
    fifth = "<apply><root/><degree><cn>5</cn></degree><cn>-32</cn></apply>"
    @test MathML.parse_str(fifth) ≈ -2.0
    @test_throws DomainError MathML.parse_str("<apply><root/><degree><cn>4</cn></degree><cn>-16</cn></apply>")
    @test_throws DomainError MathML.parse_str("<apply><root/><degree><cn>0</cn></degree><cn>0.5</cn></apply>")
    @test_throws DomainError MathML.parse_str("<apply><root/><degree><cn>0</cn></degree><cn>2</cn></apply>")

    complex_cube = """<apply><root/><degree><cn>3</cn></degree><cn type="complex-cartesian">-8<sep/>0</cn></apply>"""
    @test MathML.parse_str(complex_cube) ≈ 1 + sqrt(3) * im
    complex_root = MathML.parse_str(replace(complex_cube, "<cn>3</cn>" => "<ci>y</ci>"))
    @test Symbolics.value(substitute(complex_root, Dict(y => 3.0); fold = Val(true))) ≈ 1 + sqrt(3) * im
    @test_throws DomainError substitute(complex_root, Dict(y => 0.0); fold = Val(true))

    fixed_cube = MathML.parse_str("<apply><root/><degree><cn>3</cn></degree><ci>x</ci></apply>")
    fixed_fifth = MathML.parse_str("<apply><root/><degree><cn>5</cn></degree><ci>x</ci></apply>")
    symbolic_root = MathML.parse_str("<apply><root/><degree><ci>y</ci></degree><ci>x</ci></apply>")
    @test Symbolics.value(substitute(fixed_cube, Dict(x => -8.0); fold = Val(true))) ≈ -2.0
    @test Symbolics.value(substitute(fixed_fifth, Dict(x => -32.0); fold = Val(true))) ≈ -2.0
    @test Symbolics.value(substitute(symbolic_root, Dict(x => -8.0, y => 3.0); fold = Val(true))) ≈ -2.0
    @test build_function(symbolic_root, x, y; expression = Val(false))(-8.0, 3.0) ≈ -2.0
    @test_throws DomainError substitute(symbolic_root, Dict(x => -8.0, y => 4.0); fold = Val(true))
    @test_throws DomainError substitute(symbolic_root, Dict(x => 2.0, y => 0.0); fold = Val(true))

    str = """
    <apply><diff/>
      <bvar><ci>x</ci></bvar>
      <apply><root/><degree><ci>y</ci></degree><ci>x</ci></apply>
    </apply>
    """
    derivative = expand_derivatives(MathML.parse_str(str))
    @test Symbolics.value(substitute(derivative, Dict(x => -8.0, y => 3.0); fold = Val(true))) ≈ 1 / 12
    @test Symbolics.value(substitute(derivative, Dict(x => 0.0, y => 1.0); fold = Val(true))) ≈ 1.0
end

@testset "Piecewise root degree" begin
    str = """
    <apply><root/>
      <degree>
        <piecewise>
          <piece><cn>3</cn><apply><gt/><ci>x</ci><cn>0</cn></apply></piece>
          <otherwise><cn>4</cn></otherwise>
        </piecewise>
      </degree>
      <cn>16</cn>
    </apply>
    """
    root = MathML.parse_str(str)
    @test Symbolics.value(substitute(root, Dict(x => 1.0); fold = Val(true))) ≈ cbrt(16.0)
    @test Symbolics.value(substitute(root, Dict(x => -1.0); fold = Val(true))) ≈ 2.0
end

@testset "Piecewise radicand" begin
    str = """
    <apply><root/>
      <degree><cn>3</cn></degree>
      <piecewise>
        <piece><cn>-8</cn><apply><gt/><ci>x</ci><cn>0</cn></apply></piece>
        <otherwise><cn>27</cn></otherwise>
      </piecewise>
    </apply>
    """
    root = MathML.parse_str(str)
    @test Symbolics.value(substitute(root, Dict(x => 1.0); fold = Val(true))) ≈ -2.0
    @test Symbolics.value(substitute(root, Dict(x => -1.0); fold = Val(true))) ≈ 3.0
end

@testset "Compiled fixed root degrees" begin
    identity_root = MathML.parse_str(
        """
        <lambda>
          <bvar><ci>x</ci></bvar>
          <apply><root/><degree><cn>1</cn></degree><ci>x</ci></apply>
        </lambda>
        """
    )
    @test Base.invokelatest(identity_root, 3 + 4im) == [3 + 4im]

    for degree in (3, 5)
        root = MathML.parse_str("<apply><root/><degree><cn>$degree</cn></degree><ci>x</ci></apply>")
        compiled = build_function(root, x; expression = Val(false))
        @test compiled(-8.0 + 0.0im) ≈ complex(-8.0)^(1 / degree)
    end

    fourth = MathML.parse_str("<apply><root/><degree><cn>4</cn></degree><ci>x</ci></apply>")
    @test_throws DomainError substitute(fourth, Dict(x => -16.0); fold = Val(true))
    compiled = build_function(fourth, x; expression = Val(false))
    @test_throws DomainError compiled(-16.0)
    @test compiled(16.0) ≈ 2.0
end

@testset "Root derivative with large and small radicands" begin
    str = """
    <apply><diff/>
      <bvar><ci>x</ci></bvar>
      <apply><root/><degree><ci>y</ci></degree><ci>x</ci></apply>
    </apply>
    """
    derivative = expand_derivatives(MathML.parse_str(str))
    compiled = build_function(derivative, x, y; expression = Val(false))
    for radicand in (1.0e200, 1.0e-200)
        @test Symbolics.value(substitute(derivative, Dict(x => radicand, y => 0.5); fold = Val(true))) ≈ 2 * radicand
        @test compiled(radicand, 0.5) ≈ 2 * radicand
    end
end

@testset "Complex root derivative with respect to degree" begin
    str = """
    <apply><diff/>
      <bvar><ci>y</ci></bvar>
      <apply><root/><degree><ci>y</ci></degree><cn type="complex-cartesian">0<sep/>1</cn></apply>
    </apply>
    """
    derivative = expand_derivatives(MathML.parse_str(str))
    @test Symbolics.value(substitute(derivative, Dict(y => 0.5); fold = Val(true))) ≈ 2π * im
    @test build_function(derivative, y; expression = Val(false))(0.5) ≈ 2π * im
end

@testset "Complex root derivative with respect to radicand" begin
    str = """
    <apply><diff/>
      <bvar><ci>x</ci></bvar>
      <apply><root/>
        <degree><ci>y</ci></degree>
        <apply><plus/><ci>x</ci><cn type="complex-cartesian">0<sep/>1</cn></apply>
      </apply>
    </apply>
    """
    derivative = expand_derivatives(MathML.parse_str(str))
    @test Symbolics.value(substitute(derivative, Dict(x => 0.0, y => 0.5); fold = Val(true))) ≈ 2im
    @test build_function(derivative, x, y; expression = Val(false))(0.0, 0.5) ≈ 2im
end

#
str = """
<apply><divide/>
<ci>x</ci>
<ci>y</ci>
</apply>
"""
@test isequal(MathML.parse_str(str), x / y)

#
str = "<apply><max/><cn>2</cn><cn>3</cn><cn>5</cn></apply>"
@test isequal(MathML.parse_str(str), 5)

#
str = "<apply><min/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), min(x, y))

#
str = "<apply><minus/><cn>3</cn></apply>"
@test isequal(MathML.parse_str(str), -3)

#
str = "<apply><minus/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), x - y)

#
str = "<apply><plus/><ci>x</ci><ci>y</ci><ci>z</ci></apply>"
@test isequal(MathML.parse_str(str), x + y + z)

#
str = "<apply><rem/><ci>x</ci><ci>y</ci></apply>"
@test isequal(MathML.parse_str(str), rem(x, y))

#
# str = "<apply><gcd/><ci>a</ci><ci>b</ci><ci>c</ci></apply>" # gcd is a ways off, gröbner bases
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#
str = "<apply><abs/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), abs(x))

#
# str = """
# <apply><conjugate/>
#   <apply><plus/>
#     <ci>x</ci>
#     <apply><times/><cn>&#x2148;<!--DOUBLE-STRUCK ITALIC SMALL I--></cn><ci>y</ci></apply>
#   </apply>
# </apply>
# """
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#  lcm
# str = "<apply><lcm/><ci>a</ci><ci>b</ci><ci>c</ci></apply>"
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

# floor and ceil - RoundingMode
# str = "<apply><floor/><ci>a</ci></apply>"
# MathML.parse_str(str)
# @test isequal(MathML.parse_str(str), )

#  do we actually want it to evaluate, or maybe just return expr
str = "<apply><gt/><cn>3</cn><cn>2</cn></apply>"
@test isequal(MathML.parse_str(str), true)

#
str = "<apply><lt/><cn>2</cn><cn>3</cn><cn>4</cn></apply>"
@test isequal(MathML.parse_str(str), true)

#
str = "<apply><exp/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), exp(x))

#
str = "<apply><ln/><ci>x</ci></apply>"
@test isequal(MathML.parse_str(str), log(x))

#  dopee
str = """
<vector>
  <apply><plus/><ci>x</ci><ci>y</ci></apply>
  <cn>3</cn>
  <cn>7</cn>
</vector>
"""
@test isequal(MathML.parse_str(str), [x + y, 3, 7])

str = "<bvar><ci>x</ci></bvar>"
@test isequal(MathML.parse_str(str), (Num(variable(:x)), 1))

str = "<bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>"
@test isequal(MathML.parse_str(str), (Num(variable(:x)), 2))

str = """
<apply><diff/>
  <bvar><ci>x</ci></bvar>
  <apply><sin/><ci>x</ci></apply>
</apply>
"""
@test isequal(expand_derivatives(MathML.parse_str(str)), cos(Num(variable(:x))))

str = """
<apply><diff/>
  <bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>
  <apply><power/><ci>x</ci><cn>4</cn></apply>
</apply>
"""
@test isequal(expand_derivatives(MathML.parse_str(str)), 12 * Num(variable(:x))^2)

# macro test
ml = MathML"""
<apply><diff/>
  <bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>
  <apply><power/><ci>x</ci><cn>4</cn></apply>
</apply>
"""
@test isequal(expand_derivatives(ml), 12 * Num(variable(:x))^2)

str = """
  <lambda>
    <bvar>
      <ci> x </ci>
    </bvar>
    <bvar>
      <ci> y </ci>
    </bvar>
    <apply>
      <power/>
      <ci> x </ci>
      <ci> y </ci>
    </apply>
  </lambda>
"""
f = parse_str(str)
xml = parsexml(str).root
g = parse_lambda(xml)
@test g(3, 5) == f(3, 5) == [243]
# Symbolics v6+ uses NaNMath.pow internally for power operations, so just check it returns a symbolic expression
@test f(x, y)[1] isa Num

# parse_apply with <ci> as firstelement problem
@test_throws KeyError parse_file("data/err.xml")

# mathml_to_nums dispatches AbstractString -> Document -> Node, all yielding the
# same Vector{Num} of the <ci> symbols (math.xml has compartment, k1, S1).
@variables compartment k1 S1
fn = "data/math.xml"
doc = readxml(fn)
nums_from_node = mathml_to_nums(doc.root)
@test eltype(nums_from_node) == Num
@test Set(nums_from_node) == Set([compartment, k1, S1])
@test isequal(mathml_to_nums(doc), nums_from_node)
@test isequal(mathml_to_nums(fn), nums_from_node)
