from cadpose.joints import Port, problems


def p(size="1/2", thread="NPT", gender="male"):
    return Port("x", size, thread, gender)


def test_male_into_female_is_good():
    assert problems(p(gender="male"), p(gender="female")) == []


def test_plain_ends_are_good():
    assert problems(p(thread="press", gender="none"), p(thread="press", gender="none")) == []


def test_every_problem_is_listed():
    found = problems(p("1/2", "NPT", "male"), p("3/4", "BSPP", "male"))
    assert len(found) == 3
