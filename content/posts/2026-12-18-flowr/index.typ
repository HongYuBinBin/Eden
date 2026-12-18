#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "FLOWR (Flow Matching for Structure-Aware Ligand Generation)")

#let src = "code/"
#let C1 = rgb("#cf3f37")
#let C2 = rgb("#8b5a8f")
#let C3 = rgb("#b9760c")
#let C4 = rgb("#2d6bb3")
#let C5 = rgb("#2f8f6b")

= FLOWR (Flow Matching for Structure-Aware De Novo, Interaction- and Fragment-Based Ligand Generation)

_FLOWR: flow matching for structure-aware de novo, interaction- and fragment-based ligand generation_

2026-12-18 작성. Julian Cremer, Ross Irwin, Alessandro Tibo, Jon Paul Janet, Simon Olsson, Djork-Arné Clevert \(Pfizer Worldwide R&D · AstraZeneca · Chalmers). Nature Computational Science 6, 565–574 \(2026-05-28\). #link("https://doi.org/10.1038/s43588-026-00998-8")[10.1038/s43588-026-00998-8] · #link("https://arxiv.org/abs/2504.10564")[arXiv:2504.10564].

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문·수식·수치는 *게재판*\(Nature Computational Science, 2026-05-28\)을 2026-12-18에 읽었다. 게재판 라이선스가 #link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0]이라 *원본 그림에 직접 주석을 달 수 있었다.* 코드 대조 기준은 #link("https://github.com/jule-c/flowr")[jule-c/flowr] \[2\] `bbb8bfb`다. 본문에 없는 보충자료는 arXiv v3\(2026-05-29 갱신, 게재 다음 날 올라온 수용판\)에서 읽었다.
])

#versions(
  ("arXiv v1 · 2025-04-14", "FLOWR 최초 공개"),
  ("arXiv v3 · 2026-05-29", "게재 다음 날 올라온 수용판. 보충자료는 여기서 읽었다"),
  ("Nat Comput Sci · 2026-05-28", "Brief Communication 게재판. 이 글의 기준"),
)

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - 포켓 인코더를 *흐름 시간 #emph[t] 와 노이즈 리간드에 의존하지 않게* 설계해서, 포켓당 forward를 *한 번만* 돌리고 모든 적분 스텝이 그 인코딩을 재사용한다. 100스텝에서 PILOT 대비 *20배*, 20스텝이면 *70배* 빠르다.
  - CrossDocked2020 100표적에서 PoseBusters 유효율 *0.92 ± 0.22*. Pocket2Mol 0.76, TargetDiff 0.57, DiffSBDD *0.38* 과 견주면 세대 차이가 그대로 보인다.
  - 저자들이 PLINDER\(2024-06판\)를 걸러 만든 *SPINDR* 에서 PB 유효율 *0.88 ± 0.21* 대 PILOT *0.71 ± 0.18*, 상호작용 재현율 *47.1%* 대 *43.2%*.
  - FLOWR.MULTI는 조각마다 *시계를 따로* 둔다. #emph[t]#sub[1] = 1 로 두면 그 조각이 얼어붙어 재학습 없이 inpainting이 되고, 상호작용 조건부로 재현율이 *76.1%* 까지 오른다.
  - 코드를 맞춰 보면 포켓 인코더 층수가 논문 4층인데 기본값과 배포 스크립트가 6층이고, 배포된 학습 스크립트는 일곱 개 하이퍼파라미터 중 *네 개* 에서 논문보다 큰 모델을 세운다. 어긋나는 방향이 전부 같다.
  - ProLIF를 *"기본 설정"* 으로 돌렸다는 서술과 달리, 코드는 수소결합·이온 상호작용의 거리 기준을 명시적으로 덮어쓴다. 재현율을 다른 논문과 견주려면 이 설정부터 맞춰야 한다.
])

== 1. Introduction

=== 1.1 포켓을 매 스텝 다시 읽는 비용

포켓 조건부 생성 모델은 단백질 결합 자리를 주고 거기 맞는 리간드를 3차원으로 만든다. 확산 모델이 이 분야를 끌어왔지만 두 가지가 발목을 잡는다. 반복 확률 샘플링 탓에 *뒤틀린 형태와 드문 부분구조* 가 나오고, 다른 생성 틀보다 샘플링이 느리다.

느린 이유를 조금만 들여다보면 구조적이다. 생성은 노이즈에서 출발해 수십에서 수백 스텝을 밟는데, 그 스텝마다 모델은 리간드뿐 아니라 *포켓까지 같이* 신경망에 통과시킨다. 포켓은 스텝 내내 한 글자도 바뀌지 않는데도 그렇다#footnote[논문이 "prior models often recompute protein pocket embeddings at every sampling step"이라고 적는 바로 그 대목이다.]. 리간드가 30원자쯤일 때 포켓은 600원자까지 간다. 매 스텝 비용의 대부분이 *바뀌지 않는 것* 을 다시 읽는 데 쓰인다는 뜻이다.

바뀌지 않는 것을 왜 매번 다시 읽어야 할까?

=== 1.2 배경: 확산인가 흐름 정합인가

확산은 노이즈를 조금씩 걷어내는 확률 과정을 학습한다. 흐름 정합\(flow matching\)은 같은 일을 *결정론적인 벡터장* 으로 바꾼다. 노이즈 #emph[l]#sub[0] 와 데이터 #emph[l]#sub[1] 을 직선으로 잇고, 그 직선 위 임의의 지점 #emph[l]#sub[t] 에서 "어디로 가야 하는가"를 맞히게 학습한 뒤, 추론에서는 ODE를 Euler로 적분한다. 경로가 곧으니 스텝을 줄여도 덜 망가진다 — 이게 속도 이득의 출발점이다.

문제는 분자가 연속 값\(좌표\)과 이산 값\(원자 종류, 결합 차수\)을 같이 가진다는 것이다. FLOWR는 좌표에 연속 흐름 정합을, 원자·결합 종류에 *이산 흐름* 을 쓰고, 형식 전하는 벡터장 없이 *직접 예측* 한다. 여기에 등변 최적수송\(equivariant optimal transport\)으로 노이즈와 데이터를 짝지어 수송 비용을 줄인다.

=== 1.3 기여

- *FLOWR* — SEMLA \[3\] 위에 *별도의 포켓 인코더* 와 *등변 교차 어텐션* 을 붙인 포켓 조건부 흐름 정합 모델.
- *FLOWR.MULTI* — 조각별 시간 변수 하나로 de novo 생성과 뼈대 치환·확장·조각 연결을 한 모델에서 처리. 재학습도, 재샘플링도 없다.
- *SPINDR* — PLINDER 2024-06판\(v2\)에서 출발해 거르고 다듬은 공결정 복합체 데이터셋.
  - 리간드가 둘 이상이거나 사슬이 둘 이상인 계 제거, `oligo`·`ion`·`cofactor`·`artifact`·`fragment`·`covalent`·`other` 표시 제거
  - Schrödinger protein preparation wizard\(OPLS 2005\)로 빠진 원자 보강과 양성자화
  - ProLIF \[4\]로 원자 해상도 상호작용 행렬 — 논문 표현으로 *"all supported interaction types, |#emph[S]| = 13"*
  - PLINDER 분할을 그대로 유지해 누출 차단

== 2. Method

#wide-fig("fig-arch", "imgs/fig1_annotated.png",
  "FLOWR 개요도에 리뷰어가 번호와 메모를 더한 그림",
  [개요도 한 장에 이 글의 네 꼭짓점이 다 있다.],
  [Figure 1 from Cremer et al. \(2026\), #link("https://doi.org/10.1038/s43588-026-00998-8")[Nat Comput Sci 6, 565–574]; 주석은 리뷰어. #link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0].])

=== 2.1 포켓 인코더를 왜 밖으로 뺐을까?

#hl(1)[포켓 특징은 #emph[L]#sub[enc] 개 블록\(등변 자기 어텐션 + 등변 피드포워드\)을 지나 포켓 인코딩이 되고], 그 인코딩이 #hl(3)[등변 교차 어텐션으로 #emph[L]#sub[dec] 개 리간드 디코더 블록에 주입된다]. 여기까지는 조건부 생성의 평범한 모양이다.

결정적인 한 줄은 그다음이다. 논문은 포켓 인코더가 *흐름 시간 #emph[t] 에도 노이즈 리간드 #emph[l]#sub[t] 에도 의존하지 않는다* 고 적는다 \[1\]. 그래서 #hl(2)[리간드를 생성할 때 인코더 forward가 한 번이면 되고], 인코딩 비용이 샘플 전체에 분산된다.

#crit-note([🤔 L2061의 주석이 논문에 없는 단서를 준다 — `only for rigid SBDD`. 포켓을 굳은 것으로 두니까 캐시가 성립한다. 속도 이득은 *유연 포켓을 포기한 대가* 이기도 하다. 학습 스크립트도 `--pocket_noise fix`다.])

이게 설계의 전부다. 손실 함수도, 새 정규화도 아니고 *무엇을 무엇에 의존하지 않게 만들 것인가* 하나다. 그리고 코드에서 그대로 확인된다 — #ev("c-once")[적분 루프 바깥]에서 `get_pocket_encoding`을 한 번 부르고, 루프 안에서는 그 결과를 인자로 넘긴다. 포켓 인코더를 세우는 자리도 `train.py`의 `--arch pocket` 분기 한 곳이라, 논문의 #emph[L]#sub[enc] 와 #emph[d]#sub[inv]#super[enc] 가 어느 인자인지 헷갈릴 여지가 없다.

#gallery(links: "a-once>a-cross",
  cell("c-once",
    panel("flowr/models/fm_pocket.py", "@bbb8bfb",
      code-panel(read(src + "fm_pocket.py"), ((2059, 2080),),
        marks: ((2061, 2069, 2), (2078, 2079, 2)), badges: ("2062": 2), anchors: ("2062": "a-once"))),
    [L2062가 루프\(L2070\) *바깥* 이다. 안에서는 `pocket_equis`를 인자로 받기만 한다.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
  cell("c-cross",
    panel("flowr/models/pocket.py", "@bbb8bfb",
      code-panel(read(src + "pocket.py"), ((1576, 1586),),
        marks: ((1582, 1583, 3),), badges: ("1582": 3), anchors: ("1582": "a-cross"))),
    [포켓 인코딩이 `cond_equis`/`cond_invs`로 들어간다 — 개요도의 Pocket cross-attention.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
)

=== 2.2 조각마다 시계를 따로 두면?

FLOWR.MULTI의 아이디어는 한 문장이다. 리간드를 조각 둘로 나누고 *조각마다 시간 변수를 따로* 둔다. #emph[t]#sub[1] 과 #emph[t]#sub[2] 를 각각 균등분포에서 뽑아 보간하면, 한 분자 안에서 어떤 조각은 거의 완성돼 있고 어떤 조각은 아직 노이즈인 상태를 학습하게 된다.

그러면 추론에서 공짜로 따라오는 것이 inpainting이다. #emph[t]#sub[1] = 1 로 두면 #emph[s]#sub[1] = 0 이라 Δ#emph[t]#sub[1] = 1 이 되고, 식 \(1\)의 Euler 갱신이 이렇게 줄어든다.

#html.elem("div", attrs: (class: "decode"))[
  $ bold(l)_(1 thin bold(t)_2 + Delta bold(t)_2) = vec(#text(fill: C1)[$tilde(bold(l))_1^1$], #text(fill: C4)[$bold(l)_(bold(t)_2)^2$] + #text(fill: C3)[$Delta t_2$] dot (tilde(bold(l))_1^2 - #text(fill: C5)[$bold(l)_0^2$])) $

  #html.elem("div", attrs: (class: "chips"))[
    #html.elem("div", attrs: (class: "chip c-red"))[#html.elem("b")[l₁¹] 고정할 조각. 스텝마다 모델의 예측으로 통째로 덮어쓴다]
    #html.elem("div", attrs: (class: "chip c-blu"))[#html.elem("b")[l²t₂] 생성 중인 조각의 현재 상태]
    #html.elem("div", attrs: (class: "chip c-amb"))[#html.elem("b")[Δt₂] 그 조각만의 스텝 크기]
    #html.elem("div", attrs: (class: "chip c-grn"))[#html.elem("b")[l₀²] 그 조각의 초기 노이즈]
  ]
]

위 칸은 더 이상 적분되지 않는다. 아래 칸만 움직인다. 모델이 고정 조각에 대해 항등 사상 `l̃₁¹ = l₁¹` 을 배웠다면, 이건 DiffSBDD \[5\]가 재샘플링으로 비싸게 하던 일을 *수식 한 줄* 로 하는 것과 같다.

#crit([🤔 다만 코드는 #emph[t]#sub[1] = 1 을 쓰지 않는다. #ev("c-inpaint")[`_inpaint_times`]가 고정 마스크 자리의 시간을 *0.999* 로 채운다. 식 \(2\)는 #emph[t]#sub[1] 이 정확히 1인 극한에서 유도되고, 구현은 그 바로 앞에서 멈춘다. 같은 파일이 적분 격자 자체도 `np.linspace(0, 0.999, steps + 1)`로 잡고\(L2034\) 다른 곳에서도 시간을 `clamp(min=eps, max=1-eps)`로 자르니 수치 안전장치로 보이지만, "remain fixed to be the predictions of the model"이 엄밀히 성립하는 건 극한에서다.])

#gallery(links: "",
  cell("c-inpaint",
    panel("flowr/models/fm_pocket.py", "@bbb8bfb",
      code-panel(read(src + "fm_pocket.py"), ((1014, 1016),),
        marks: ((1015, 1015, 1),), badges: ("1015": 1))),
    [논문의 #emph[t]#sub[1] = 1 이 코드에서는 0.999다.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
  cell("c-clamp",
    panel("flowr/models/fm_pocket.py", "@bbb8bfb",
      code-panel(read(src + "fm_pocket.py"), ((253, 256),),
        marks: ((255, 255, 1),), badges: ("255": 1))),
    [같은 파일의 다른 보간도 시간을 양 끝에서 잘라 둔다 - 수치 안전장치로 읽힌다.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
)

=== 2.3 상호작용은 몇 종인가?

#margin-img("imgs/fig1_annotated.png", "FLOWR 개요도 축소판", [2.1의 개요도. 마커 4가 이 행렬이다.])

개요도의 #hl(4)[Protein-ligand features] 행렬이 FLOWR.MULTI의 둘째 조건이다. SPINDR을 만들 때 ProLIF를 *기본 설정으로 돌려 지원되는 모든 유형* 을 넣었다고 논문은 적는다 — |#emph[S]| = 13.

데이터셋이 13종을 담는다는 것과 모델이 13종으로 조건화한다는 것은 다른 말이다. 보충자료 §3.4가 그 구분을 적어 둔다 — 조건부 생성에는 수소결합 둘\(리간드 수용체·공여체\), π-π 스태킹, 할로젠 결합\(리간드 공여체\), π-양이온, 양이온-π, 음이온성, 양이온성의 *여덟 종* 만 쓴다. 보충 Figure S4 캡션도 "SPINDR은 ProLIF가 지원하는 모든 상호작용을 담지만, 조건부 생성에는 위 상호작용에 집중한다"고 적는다#footnote[본문만 읽으면 13종으로 읽히기 쉽다. 나도 초고에서 그렇게 썼다가 보충자료를 열고 고쳤다.].

코드의 목록은 아홉 개다.

#code-panel(read(src + "pocket_util.py"), ((49, 65),),
  marks: ((52, 55, 4),), badges: ("51": 4), anchors: ("51": "a-prolif"))

주석 처리된 네 줄\(`Hydrophobic`, `VdWContact`, `MetalAcceptor`, `MetalDonor`\)은 보충자료의 서술과 맞는다. 주석 둘째 줄이 이 목록을 "부분집합을 골라 쓰라"는 메뉴로 설명하니, 첫 줄의 "All possible"도 모순이 아니다. 남는 차이는 하나, *`XBAcceptor`* 다 — 보충자료는 할로젠 결합을 리간드가 공여체인 쪽만 적는데 코드는 리간드가 수용체인 쪽도 채널로 둔다. `train.py`는 상호작용 채널 수를 `len(PROLIF_INTERACTIONS) + 1`, 즉 *10* 으로 잡는다.

#crit([🤔 종류 수보다 큰 틈은 *"기본 설정"* 이라는 말에 있다. 논문은 ProLIF를 default settings로 돌렸다고 적지만, 지문을 만드는 코드는 `parameters=self.INTERACTION_PARAMETERS`를 함께 넘기고 그 딕셔너리가 HBAcceptor 거리 *3.7 Å* 과 커스텀 donor SMARTS, HBDonor *3.7*, CationPi/PiCation *5.5*, Anionic/Cationic *5* 를 명시적으로 덮어쓴다. `count=True`도 기본값이 아니다. 재현율 47.1%와 76.1%는 이 기준 아래의 값이다.])

#code-panel(read(src + "interaction_util.py"), ((34, 44), (121, 125)),
  marks: ((35, 43, 4),), badges: ("34": 4))

#crit-note([🤔 목록은 저장소 안에 세 벌 있는데, 셋째는 아예 돌아가지 않는다. `util/metrics.py`의 `InteractionAccuracy`\(목록은 L587–597\)는 소수성·반데르발스를 포함한 *다른* 아홉 종을 등록해 두고, `compute()`가 어디에서도 할당되지 않는 `self.get_interaction_arr`를 참조한다\(L664, L730\). 저장소 전체에서 이 클래스는 한 번도 인스턴스화되지 않는다 — 죽은 코드다.])

빠진 소수성·반데르발스 접촉은 ProLIF 지문에서 수가 압도적이고, 포켓 안에 분자를 놓기만 해도 어느 정도 맞는다. 그 둘을 빼고 극성·이온·방향족 접촉만 세면 재현율은 더 어려워진다 — 논문도 코드도 이 비교를 해 보지 않았으니 내 추정이지만, 방향은 PoseCheck가 반데르발스와 소수성 접촉이 기준선에 가장 가깝다고 보고한 것과 맞는다 \[6\]. 어느 쪽이든 이 논문의 재현율을 다른 논문과 견주려면 집합과 거리 기준부터 맞춰야 한다.

== 3. Results

#callout("✏️", kind: "define", [
  *PoseBusters 유효율\(PB-validity\)이 뭔가?* PoseBusters \[8\]는 생성·도킹된 리간드 포즈를 물리적으로 말이 되는지 항목별로 거른다 — 결합 길이와 각도가 정상 범위인지, 고리가 평면인지, 분자가 스스로 겹치지 않는지, 그리고 단백질과 충돌하지 않는지. *전 항목을 통과한 분자의 비율* 이 PB 유효율이다. RDKit 유효율이 "SMILES로 읽히는가"라는 2차원 질문이라면, PB 유효율은 "이 3차원 포즈가 실제로 존재할 수 있는가"를 묻는다. 그래서 포켓 조건부 생성에서는 이쪽이 진짜 지표다.
])

=== 3.1 포즈는 얼마나 타당한가?

#lead([CrossDocked2020 100표적 × 100분자에서 FLOWR가 전 항목 1위다.])

#crit-note([🤔 수치를 옮길 때 어느 표인지부터 볼 것. 결합각 W#sub[1] *0.96*, 결합길이 *0.27* 은 CrossDocked 표의 값이고, SPINDR 표에서 같은 두 항목은 *1.08* 과 *0.35* 다. 변형 에너지도 87.83\(CrossDocked\)과 90.05\(SPINDR\)로 갈린다. 두 벤치마크가 몇 문단 떨어져 있어 섞기 쉽다 — 나도 초고에서 이 둘을 "프리프린트 대 게재판 차이"로 잘못 읽었다가 팩트체크에서 잡혔다.])

- PoseBusters 유효율 *0.92 ± 0.22*. 2위 PILOT 0.83 ± 0.33, Pocket2Mol 0.76, DrugFlow 0.75, TargetDiff 0.57, DiffSBDD *0.38*.
- 변형 에너지 *87.83 ± 74.30* 으로 가장 낮고, Vina 평균 *−6.29 ± 1.56*, 최소화 후 *−6.48 ± 1.45*.
- 결합각 Wasserstein 거리 *0.96*, 결합길이 *0.27*.
- 추론 시간 *12.05 ± 8.01초*.

#wow([🤯 1세대 자기회귀\(Pocket2Mol 0.76\)가 2세대 확산\(TargetDiff 0.57, DiffSBDD 0.38\)보다 물리적 타당성이 *높다.* 3D 조건을 더 많이 준 쪽이 더 안 맞는 포즈를 낸다는 PoseCheck \[6\]의 지적이 같은 표 안에서 재연된다.])


SPINDR 쪽에서는 PILOT만 상대한다. RDKit 유효율 *0.94 ± 0.24* 대 *0.79 ± 0.39*, PB 유효율 *0.88 ± 0.21* 대 *0.71 ± 0.18*. PoseCheck 충돌 수는 FLOWR *5.25 ± 2.21*, PILOT *6.28 ± 2.61* 이고 테스트셋이 *4.24* 다.

=== 3.2 얼마나 빠른가?

#lead([100스텝에서 PILOT 대비 20배, 20스텝이면 70배다.])

논문은 이 이득을 "아키텍처와, 벡터장 적분 때 forward가 한 번뿐인 포켓 인코더" 덕으로 돌린다. 2.1에서 본 L2062가 그 한 줄이다. 적분 스텝을 20까지 줄여도 성능 손실이 "비교적 작다"는 것이 70배의 전제다.

#crit([🤔 속도 비교에서 빠진 조건을 같이 적어야 한다. 캐시가 성립하는 건 포켓이 *굳어 있을 때* 뿐이고\(코드 주석 `only for rigid SBDD`\), 학습도 `--pocket_noise fix`로 돌린다. 유연 포켓으로 가면 이 설계의 이득이 그대로 사라진다. 논문 본문은 이 전제를 속도 문장 옆에 적지 않는다.])

=== 3.3 상호작용은 얼마나 되살리나?

#lead([FLOWR 47.1% 대 PILOT 43.2%. 그런데 같이 봐야 할 숫자는 성공률이다.])

- 수소 없이: 재현율 *47.1%* 대 *43.2%*, 성공률 *90.4%* 대 *75.5%*.
- 수소 명시: 재현율 *42.5%* 대 *26.5%*, 성공률 *67.9%* 대 *49.8%*.
- FLOWR.MULTI\(상호작용 기반 조각화\): 평균 재현율 *76.1%*, 다양성 0.83\(FLOWR 0.86\), Vina *−7.18* 대 *−6.93*.

#crit([🤔 재현율 격차는 3.9%p인데 성공률 격차는 *14.9%p* 다. 성공률은 논문 정의로 "*RDKit과 PoseBusters를 모두 통과한* 리간드 가운데 지문을 뽑을 수 있었던 비율"이고, 재현율은 *그 부분집합 위에서만* 계산된다. 분모가 모델마다 다르다는 뜻이라, 두 숫자를 따로 읽으면 격차를 과소평가한다. 다만 그 부분집합이 재현하기 더 쉬운 리간드인지는 논문에도 코드에도 근거가 없다. 논문이 성공률을 같이 보고하는 건 정직한 처리다.])

76.1%는 결이 다른 숫자다. 상호작용 프로파일을 *조건으로 넣고* 그걸 되살렸는지 재는 것이라, 47.1%와 나란히 놓을 값이 아니다. 논문은 둘을 다른 절에서 다루며 구분한다.

=== 3.4 수소를 명시하면 왜 무너지나?

#lead([두 모델 다 유효율이 크게 떨어진다.])

RDKit 유효율이 FLOWR *0.64 ± 0.48*, PILOT *0.52 ± 0.50* 으로, PB 유효율은 *0.60 ± 0.22* 와 *0.47 ± 0.14* 로 내려간다. 흥미로운 건 변형 에너지는 *오히려 좋아진다* 는 것이고, 저자들은 떨어진 유효율의 원인이 분자 내부 기하가 아니라 *리간드-단백질 충돌* 이라고 PoseBusters 항목별로 짚는다.

PoseCheck가 SBDD 생성 모델에 권고한 세 가지 중 하나가 "비용을 감수하고 수소를 명시하라"였다. 그 권고를 따르면 유효율 지표가 무너진다는 것을 이 표가 보여준다 — 수소결합 기하를 제대로 잡으라는 요구와 현행 유효율 지표가 정면으로 맞서는 자리다.

=== 3.5 논문의 모델을 코드로 다시 세울 수 있나?

논문은 아키텍처를 한 문장으로 못박는다. 포켓 인코더 *4층*\(#emph[d]#sub[inv]#super[enc] = 256\), 리간드 디코더 *12층*\(#emph[d]#sub[inv]#super[dec] = 384\), 양쪽 #emph[d]#sub[equi] = 64, 잠재 어텐션 #emph[d]#sub[ℓ] = 64, 헤드 *32개*. `train.py`의 `--arch pocket` 분기가 이 인자들을 그대로 `PocketEncoder`와 `LigandGenerator`에 넘기니 대응은 깔끔하다.

#wide-fig("fig-hp", "imgs/hparams.png",
  "논문 값, 코드 기본값, 배포된 학습 스크립트의 하이퍼파라미터 비교",
  [일곱 개 중 넷이 어긋나고, 어긋나는 방향이 전부 같다.],
  [논문 Results 본문과 jule-c/flowr \@ `bbb8bfb`의 값으로 리뷰어가 그림.])

- 포켓 인코더 층수만 *기본값에서 이미* 어긋난다 — 논문 4층, `DEFAULT_POCKET_N_LAYERS = 6`.
- 나머지 셋은 README가 실행하라고 안내하는 `scripts/train_spindr.sh`가 키운다 — `--d_model 512`\(논문 384\), `--pocket_d_model 384`\(논문 256\), `--n_coord_sets 256`\(논문 #emph[d]#sub[equi] = 64\).
- #emph[L]#sub[dec], #emph[d]#sub[ℓ], #emph[n]#sub[heads] 세 개는 세 값이 모두 같다.

#gallery(links: "",
  cell("c-def",
    panel("flowr/train.py", "@bbb8bfb",
      code-panel(read(src + "train.py"), ((44, 51),),
        marks: ((47, 47, 1), (50, 50, 1)), badges: ("47": 1))),
    [기본값에서 포켓 인코더가 6층, 등변 차원이 128이다.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
  cell("c-script",
    panel("scripts/train_spindr.sh", "@bbb8bfb",
      code-panel(read(src + "train_spindr.sh"), ((11, 22),),
        marks: ((17, 21, 1),), badges: ("17": 1))),
    [README가 가리키는 학습 스크립트는 더 큰 모델을 세운다.],
    [jule-c/flowr, 발췌와 강조는 리뷰어.]),
)

#crit-note([🤔 FLOWR.MULTI 쪽에도 같은 틈이 있다. 학습 스크립트는 `--interaction_inpainting`, `--scaffold_inpainting`, `--func_group_inpainting`을 켜지만 `--linker_inpainting`은 *주석 처리* 돼 있다. 논문이 지원한다고 적은 네 과제 중 조각 연결\(fragment linking\)은 이 스크립트로는 학습되지 않는다.])

공정하게 적자면 README는 이 스크립트가 "배치 크기, 학습률, 네트워크 구조 같은 하이퍼파라미터를 설정"하니 "필요에 맞게 고치라"고 적는다. 그러니 이건 거짓말이 아니라 *템플릿* 이다. 문제는 그러면 논문의 설정이 저장소 어디에도 남아 있지 않다는 것이다. 실제로 `flowr/gen/` 아래 네 진입점\(`predict.py`, `predict_multi.py`, `generate_from_smol.py`, `generate_from_pdb.py`\)이 모두 모델을 세울 때 인자가 아니라 체크포인트의 `hyper_parameters`를 읽는다. *재현하려는 사람에게 믿을 만한 기록은 코드도 스크립트도 아니고 Zenodo의 체크포인트다.*

== 4. Conclusion

FLOWR가 한 일은 손실을 바꾼 게 아니라 *의존 관계를 하나 끊은* 것이다. 포켓 인코더를 흐름 시간과 노이즈 리간드로부터 떼어 내니 포켓당 forward가 한 번이 되고, 거기서 20–70배가 나왔다. PoseBusters 0.92와 상호작용 재현 76.1%는 그 위에 얹힌 결과다. 설계 하나가 수치 전체를 설명하는 논문은 드물고, 그 점에서 잘 쓰인 Brief Communication이다. 저자들이 변형 에너지가 테스트셋과 맞지 않는다는 것과 수소를 명시하면 유효율이 무너진다는 것을 *스스로 표로 싣는다* 는 것도 적어 둘 만하다.

열어 둔 질문 셋.

- *굳은 포켓이 전제인 속도를 어디까지 믿을 수 있나.* 캐시는 포켓이 움직이지 않을 때만 성립한다. 유연 포켓이나 공결정 구조가 없는 표적으로 가면 이 설계의 이득이 어떻게 변하는지는 이 논문 안에 없다.
- *재현율을 다른 논문과 어떻게 견줄 것인가.* 집합은 보충자료에 적혀 있지만\(여덟 종, 코드는 `XBAcceptor`가 더 붙은 아홉 종\), 거리 기준은 "기본 설정"이라는 서술과 달리 코드에서 덮어써져 있다. 같은 47.1%라도 다른 논문의 47.1%와 같은 자를 쓴 값이 아니다.
- *체크포인트 바깥에 설정이 남지 않는 문제.* 코드와 스크립트가 논문의 모델과 다르면, 저장소는 재현의 근거가 아니라 참고 자료가 된다. 후속인 #link("https://doi.org/10.1038/s41467-026-74130-9")[FLOWR.ROOT] \[7\]가 이 부분을 어떻게 다루는지는 따로 한 편으로 보려 한다.

읽어 주셔서 고맙습니다. 틀린 곳이나 더 볼 만한 지점이 있으면 알려 주세요.

== References

1. #link("https://doi.org/10.1038/s43588-026-00998-8")[FLOWR: flow matching for structure-aware de novo, interaction- and fragment-based ligand generation] — Cremer et al., Nat Comput Sci 6, 565–574 \(2026\). CC BY 4.0.
2. #link("https://github.com/jule-c/flowr")[jule-c/flowr] — 공식 구현, 커밋 `bbb8bfb`. README도 논문의 Code availability도 MIT License라고 적지만, 저장소에 LICENSE 파일이 없다\(`git ls-files | grep -i licen` 결과 없음\).
3. #link("https://proceedings.mlr.press/v258/irwin25a.html")[SemlaFlow – Efficient 3D Molecular Generation with Latent Attention and Equivariant Flow Matching] — Irwin, Tibo, Janet & Olsson, AISTATS 2025, PMLR 258:3772–3780 \(#link("https://doi.org/10.48550/arXiv.2406.07266")[arXiv:2406.07266]\). FLOWR가 올라선 SEMLA 아키텍처.
4. #link("https://doi.org/10.1186/s13321-021-00548-6")[ProLIF: a library to encode molecular interactions as fingerprints] — Bouysset & Fiorucci, J Cheminform 13, 72 \(2021\).
5. #link("https://doi.org/10.1038/s43588-024-00737-x")[Structure-based drug design with equivariant diffusion models] — Schneuing et al., Nat Comput Sci \(2024\).
6. #link("https://doi.org/10.48550/arXiv.2308.07413")[Benchmarking Generated Poses: How Rational is Structure-based Drug Design with Generative Models?] — Harris et al. \(2023\). 도구 이름은 POSECHECK다.
7. #link("https://doi.org/10.1038/s41467-026-74130-9")[FLOWR.ROOT — A flow matching-based foundation model for joint multi-purpose structure-aware 3D ligand generation and affinity prediction] — Cremer et al., Nat Commun 17:5883 \(2026\).
8. #link("https://doi.org/10.1039/D3SC04185A")[PoseBusters: AI-based docking methods fail to generate physically valid poses or generalise to novel sequences] — Buttenschoen, Morris & Deane, Chem Sci 15, 3130–3139 \(2024\).

#emph[형식은 #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[Ramith Hettiarachchi의 ESM-2 리뷰]를 본떴다.]

#review-scripts()
