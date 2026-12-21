#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "ETAP (Ensemble Prediction of Task Affinity for Efficient Multi-Task Learning)")

#set math.equation(numbering: none)
#let critp(body) = crit(html.elem("p", body))
#let wowp(body) = wow(html.elem("p", body))

#let src = "code/"
#let gh = "https://github.com/aronlaszka/ETAP/blob/7fa37690255383b20a515c44427106d9d169876f/"
#let C1 = rgb("#cf3f37")
#let C2 = rgb("#8b5a8f")
#let C3 = rgb("#b9760c")
#let C4 = rgb("#2d6bb3")

= ETAP (Ensemble Prediction of Task Affinity for Efficient Multi-Task Learning)

_Ensemble Prediction of Task Affinity for Efficient Multi-Task Learning_

2026-12-21 작성. Afiya Ayman, Ayan Mukhopadhyay, Aron Laszka (펜실베이니아 주립대 · 윌리엄앤드메리대). ICLR 2026. #link("https://arxiv.org/abs/2602.18591v1")[arXiv:2602.18591 v1] · #link("https://openreview.net/forum?id=RuVT3PeX1M")[OpenReview] · #link("https://iclr.cc/virtual/2026/poster/10009457")[ICLR 포스터].

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문·표·부록은 arXiv *v1*\(2026-02-20) HTML 전문을 2026-12-21에 읽었고, 인용한 표 숫자는 같은 날 HTML 표에서 다시 대조했다. 이 판의 라이선스는 arXiv 기본 배포 허락(non-exclusive distribution)이라 *논문 그림은 한 장도 옮기지 않았다.* 이 글의 그림은 전부 논문의 서술과 표 숫자로 내가 다시 그린 것이다. 코드 대조 기준은 #link("https://github.com/aronlaszka/ETAP")[aronlaszka/ETAP] \[2\]의 `7fa3769`\(2026-03-10)다. 저장소에 라이선스 표시가 없어서, 아래 코드 패널에는 인용하는 줄만 원래 줄 번호 그대로 남긴 발췌본을 쓴다.
])

#versions(
  ("v1 · 2026-02-20", "arXiv 유일판. ICLR 2026 게재판과 같은 원고. 이 글의 기준"),
  ("코드 · 2026-02-19", "저장소 첫 공개(d58a356). 2026-03-10에 README에 결과 표 추가(7fa3769)"),
)

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - 과제가 n개면 묶을 수 있는 그룹이 2#super[n]개 가까이 된다. ETAP는 *MTL 학습 한 번* 에서 나오는 과제별 기울기로 친화도 점수를 만들고, *학습 그룹 5–10개* 의 실제 이득으로 그 점수를 보정해 아무 그룹의 이득이나 예측한다.
  - 학습 그룹 10개로 그룹 이득 예측 상관이 CelebA *0.45*, ETTm1 *0.84*, Chemical *0.50*, Ridership *0.74*. 같은 비용의 MTGNet은 0.22–0.61, 학습 그룹 없이 친화도만 쓰는 TAG는 0.05–0.47이다.
  - 친화도 점수 계산은 TAG보다 *46%, 71%, 9%, 63%* 빠르고, 쌍별 이득과의 상관도 네 데이터셋 모두 TAG보다 높다(예: CelebA 0.32 대 0.16).
  - 예측으로 고른 그룹의 총손실은 12칸 중 *10칸* 에서 비교 방법 중 가장 낮고, 정답 그룹보다 *1.0–5.5%* 높다. 다만 ETTm1과 Chemical에서 TAG와의 차이는 0.01–0.12로 ETAP 자신의 표준편차 안이고, TAG가 이기는 칸이 둘 있다.
  - 코드를 따라가면 ETAP 점수는 TAG의 "한 스텝 미리 가 보기"를 *1차 근사* 한 것이다(코드 이름부터 `ITA Approximation`). 공개 스크립트의 모멘텀 항 기본값은 꺼져 있고, ETTm1 구현에서는 과제별 기울기가 *누적된 채* 쓰이는 것으로 보인다. 예측기를 학습시킬 이득 데이터는 저장소에 없다.
])

== 1. Introduction

=== 1.1 같이 배울 과제를 고르는 데 왜 이렇게 비싼가

다중 과제 학습(Multi-Task Learning, MTL)은 여러 과제를 한 모델로 함께 학습시켜 서로에게서 배우게 하는 방법이다. 문제는 아무 과제나 묶으면 오히려 성능이 떨어진다는 것이다(음전이). 그래서 "어떤 과제끼리 묶을 것인가"를 정해야 한다.

가장 확실한 방법은 모든 그룹을 다 학습해 보는 것이다. 그런데 과제 9개짜리 CelebA만 해도 두 과제 이상인 그룹이 2#super[9] − 9 − 1 = *502개* 다. 쌍만 보는 HOA \[5\]도 9 × 8 / 2 = *36번* 의 MTL 학습이 필요하고, 그룹을 고를 때마다 이게 반복된다.

학습을 거의 하지 않고, 어느 그룹이 이득일지 미리 알 수는 없을까?

=== 1.2 배경: 학습을 들여다볼 것인가, 결과로부터 배울 것인가

기존 해법은 두 줄기다.

- *화이트박스* — 모든 과제를 한 모델로 학습시키면서, 한 과제의 업데이트가 다른 과제의 손실을 얼마나 줄이는지 잰다. 대표가 TAG \[3\]다. 매 스텝 과제마다 "그 과제 기울기로만 한 스텝 갔다면"의 가상 업데이트를 실제로 해 보고 다른 과제들의 손실을 다시 잰다. 학습이 한 번이라 싸지만, 결과는 쌍별 점수뿐이고 실제 이득과 눈금이 다르다.
- *데이터 기반* — 그룹 몇 개를 실제로 학습해 이득을 잰 뒤, 그걸 정답으로 다른 그룹의 이득을 예측하는 메타 모델을 학습한다. MTGNet \[4\], Linear Surrogate \[6\]가 여기에 속한다. 그룹 단위로 바로 예측하지만, 학습 그룹이 적으면 불안정하다.

ETAP는 둘을 *잇는다*. 화이트박스 점수를 입력 특징으로 삼고, 그 점수가 틀리는 부분만 소수의 실제 이득으로 배운다.

#callout("✏️", kind: "define", [
  *MTL 이득* — 그룹 G에서 과제 t를 함께 학습했을 때, 과제 t 혼자 학습한 모델(STL)보다 손실이 몇 % 줄었는지(식 1). 양수면 함께 배우는 게 이득, 음수면 음전이다. 이 논문의 손실은 *테스트셋* 에서 잰다. ETAP가 예측하려는 값이 바로 이것이고, 과제 묶기의 목표는 그룹 수 B 이하로 과제마다 가장 큰 이득을 주는 그룹을 고르는 것이다(식 2).
])

=== 1.3 이 논문이 하는 일

- *친화도 점수* — MTL 학습 한 번으로 모든 과제 쌍의 점수를 만든다
  - 과제별 기울기와 과제별 업데이트의 내적을 손실로 나눈다(식 5)
  - 그룹 점수는 쌍별 점수의 평균(식 7)
- *두 단계 보정* — 학습 그룹 |G#sub[train]| = 5–10개의 실제 이득으로
  - 1단계: B-스플라인 + 릿지 회귀로 점수를 이득 눈금으로
  - 2단계: 1단계의 잔차를 그룹 멤버십으로 예측
- *실험* — 네 데이터셋, 그룹 선택은 Standley 외 \[5\]의 분기한정 탐색
  - CelebA(얼굴 속성 9개), ETTm1(전력 시계열 7개), Chemical(MHC-I 결합 10개)
  - Ridership(버스 노선별 승객 수 10개) — 저자들이 새로 만들어 공개한 데이터

== 2. Method

=== 2.1 MTL 한 번으로 과제 사이의 친화도를 어떻게 재나?

공유 인코더 θ#sub[s]를 가진 MTL 모델을 모든 과제로 한 번 학습시키면서, 매 스텝 이 질문을 던진다. "과제 i의 기울기로만 한 스텝 갔다면 과제 j의 손실은 얼마나 줄었을까?" 추론의 사슬은 이렇다.

+ 과제 i만으로 한 스텝 가면 공유 파라미터가 Δθ#sub[i] = βv − η∇L#sub[i] 만큼 움직인다(식 4, 모멘텀 β 포함).
+ 그 결과 과제 j의 손실은 1차 근사로 L#sub[j]\(θ + Δθ#sub[i]) ≈ L#sub[j] + ∇L#sub[j] · Δθ#sub[i] 가 된다.
+ 그러니 −∇L#sub[j] · Δθ#sub[i] 를 L#sub[j]로 나누면 "과제 j 손실이 몇 % 줄었나"의 근사가 된다. 이것이 식 5의 점수다.
+ 이 값은 스텝마다 크게 흔들리므로(부록 F) K 스텝 전체를 평균한다(식 6). 그룹 점수는 같은 그룹 안 다른 과제들에서 온 점수의 평균이다(식 7).

#wide[
  #html.elem("div", attrs: (class: "decode"))[
    $ #text(fill: C3)[$z^k_(t_i -> t_j)$] = (#text(fill: C1)[$[nabla_(theta_s) L^k_(t_j)]$] dot #text(fill: C4)[$[eta nabla_(theta_s) L^k_(t_i) - beta v^(k-1)]$]) / #text(fill: rgb("#3a7d44"))[$L^k_(t_j)$] $
    #html.elem("div", attrs: (class: "chips"))[
      #html.elem("div", attrs: (class: "chip c-amb"))[#html.elem("b")[z] 스텝 k에서 과제 i가 과제 j에 주는 친화도. 양수면 i의 업데이트가 j의 손실을 줄인다(도움), 음수면 늘린다(방해).]
      #html.elem("div", attrs: (class: "chip c-red"))[#html.elem("b")[∇L#sub[j]] 받는 쪽 과제 j의 손실을 공유 파라미터로 미분한 기울기. 원래 학습에서 이미 계산된다는 것이 저자들의 주장이다.]
      #html.elem("div", attrs: (class: "chip c-blu"))[#html.elem("b")[ηg − βv] 과제 i만으로 갔을 때의 업데이트에 부호를 뒤집은 것. η는 학습률, β와 v는 모멘텀 계수와 직전 속도. 모멘텀이 없으면 η∇L#sub[i]만 남는다.]
      #html.elem("div", attrs: (class: "chip c-grn"))[#html.elem("b")[L#sub[j]] 과제 j의 현재 손실로 나눠 "몇 %"로 만든다. 손실 크기가 다른 과제끼리 비교할 수 있게 하는 정규화다.]
    ]
  ]
]

TAG와 비교하면 차이가 선명하다.#footnote[저자들도 §3.2에서 그룹 점수를 "1차 근사"라고 부르지만, TAG의 미리 가 보기를 선형화한 것이라는 연결은 본문에 없다.] TAG는 2번의 근사를 하지 않는다. 과제마다 파라미터를 실제로 Δθ#sub[i]만큼 옮겨 놓고 forward를 다시 돌려 손실을 잰다. ETAP는 그 forward를 내적 하나로 바꾼 것이다. 저자들은 이걸 "개선된 화이트박스 기법"이라 부르는데, #ev("gal-tag")[공개 코드]는 이 점수를 처음부터 `ITA Approximation`, 즉 *TAG 점수(ITA)의 근사* 라고 부른다.

=== 2.2 점수와 이득의 눈금이 다르면? (Enter the ensemble)

친화도 점수에는 저자들이 스스로 짚는 한계가 둘 있다. 눈금이 이득과 다르고, 쌍별 점수의 평균이라 고차 상호작용을 못 본다. 그래서 학습 그룹의 실제 이득으로 두 번 보정한다.

+ #mk(1) MTL 한 번으로 #hl(1)[쌍별 친화도 점수를 만들고] 그룹 점수로 평균한다.
+ #mk(2) #hl(2)[B-스플라인 기저로 점수를 펼친 뒤 릿지 회귀] 로 이득에 맞춘다. 입력은 (그룹, 과제) 쌍마다 그룹 점수 하나, 출력은 그 과제의 이득이다. 비선형이지만 모든 과제가 *같은 곡선 하나* 를 공유한다.
+ #mk(3) 남은 잔차를 #hl(3)[그룹 멤버십 벡터(멀티핫)로 릿지 회귀] 한다. "과제 A와 B가 같이 있으면 늘 예측보다 좋다" 같은, 점수가 못 보는 조합 효과를 여기서 잡는다.
+ #mk(4) 두 예측을 더한 값으로 #hl(4)[분기한정 탐색이 그룹 B개를 고른다].

#ev("fig-pipe")[파이프라인 전체]를 그리면 이렇다.

#wide-fig-mn("fig-pipe", "imgs/pipeline.png", "ETAP 파이프라인",
  "위는 학습 한 번에서 나오는 점수, 아래는 소수 그룹의 실제 이득. 손글씨는 공개 코드에서 확인한 것.",
  [논문 \[1\] Figure 1, §3, 부록 B.2의 서술을 바탕으로 리뷰어가 다시 그림(원 그림은 재사용 허락이 없다). 줄 번호는 \[2\] @ `7fa3769`의 `chemical_scripts/affinity_score_calculation.py`, `ETTm1_scripts/exp/exp_calculate_affinity.py`, `ETAP/Baseline_Prediction.py`, `ETAP/Residual_Prediction.py`.])

*학습* — 데이터셋마다 백본이 다르다. CelebA는 ResNet-18, ETTm1은 Autoformer, Chemical은 32·16 유닛 FFNN, Ridership은 양방향 LSTM 인코더다. 하이퍼파라미터는 모두 학습 그룹 안에서 교차검증으로 고른다. *평가* — 테스트 그룹(CelebA 130개, ETTm1 40개, Chemical 230개, Ridership 200개)에서 예측 이득과 실제 이득의 상관과 R²를 본다. 예측은 10번, 그룹 선택은 6번 반복했다.

=== 2.3 그림·본문·코드는 어떻게 이어지나

친화도 점수가 정말 "TAG의 근사"인지는 두 함수를 나란히 놓으면 보인다. 둘 다 과제별 기울기를 같은 방식으로 구한 뒤, TAG는 과제마다 파라미터를 옮기고 forward를 다시 돌리고, ETAP는 행렬곱 한 번으로 끝낸다.

#gallery(links: "a-tg>a-eg",
  cell("gal-tag",
    panel("chem_affinity.py", "@7fa3769 · TAG(ITA) 스텝",
      code-panel(read(src + "chem_affinity.py"), ((613, 615), (629, 629), (643, 657)),
        marks: ((613, 615, 1),),
        badges: ("613": 1),
        anchors: ("613": "a-tg"))),
    "TAG: 과제마다 파라미터를 옮기고(L643–644) forward를 다시 돌려 손실 감소율을 잰다(L646–655).",
    [\[2\] `chemical_scripts/affinity_score_calculation.py`. 라이선스 표시 없음, 인용한 줄만 발췌. 표시는 리뷰어.]),
  cell("gal-etap",
    panel("chem_affinity.py", "@7fa3769 · ETAP 스텝",
      code-panel(read(src + "chem_affinity.py"), ((697, 704), (712, 728), (739, 748), (765, 770)),
        marks: ((699, 700, 1), (739, 748, 1)),
        badges: ("699": 1, "745": 1),
        anchors: ("699": "a-eg"))),
    "ETAP: 같은 과제별 기울기로 G·Uᵀ 행렬곱 한 번, 손실과 학습률로 나눈다. 실제 업데이트는 그 기울기들의 합이다(L703, L770).",
    [\[2\] 같은 파일. 화살표는 두 함수가 과제별 기울기를 똑같이 구한다는 표시.]),
)

ETTm1(PyTorch) 구현과 그룹 점수 함수도 같이 본다.

#gallery(links: "",
  cell("gal-ettm1",
    panel("ettm1_affinity.py", "@7fa3769 · ETTm1 ETAP 스텝",
      code-panel(read(src + "ettm1_affinity.py"), ((186, 186), (216, 220), (228, 236), (307, 310)),
        marks: ((228, 236, 1), (309, 310, 1)),
        badges: ("236": 1, "309": 1))),
    "과제마다 backward 후 기울기를 복사하는데, 지우는 것은 복제 모델(tmp_model)의 기울기다. 손실로 나누는 줄은 주석 처리돼 있다.",
    [\[2\] `ETTm1_scripts/exp/exp_calculate_affinity.py`. 발췌.]),
  cell("gal-group",
    panel("Baseline_Prediction.py", "@7fa3769 · 그룹 점수(식 7)",
      code-panel(read(src + "Baseline_Prediction.py"), ((77, 85),),
        marks: ((77, 85, 1),),
        badges: ("80": 1))),
    "그룹 점수는 같은 그룹 다른 과제에서 온 쌍별 점수의 평균. 식 7과 글자 그대로 같다.",
    [\[2\] `ETAP/Baseline_Prediction.py`. 발췌.]),
)

#gallery(links: "",
  cell("gal-s1",
    panel("Baseline_Prediction.py", "1단계 · B-스플라인 + 릿지",
      code-panel(read(src + "Baseline_Prediction.py"), ((1097, 1116),),
        marks: ((1097, 1116, 2),),
        badges: ("1102": 2))),
    "차수 2–6, 릿지 α 0.001–1은 부록 B.2와 같다. 매듭 수 상한은 다르다.",
    [\[2\] 발췌.]),
  cell("gal-files",
    panel("Baseline_Prediction.py", "어떤 점수 파일을 읽나",
      code-panel(read(src + "Baseline_Prediction.py"), ((1482, 1484), (1487, 1489), (1492, 1494), (1497, 1499)),
        marks: ((1484, 1484, 1), (1489, 1489, 1), (1494, 1494, 1), (1499, 1499, 1)),
        badges: ("1484": 1, "1494": 1))),
    "CelebA·Chemical은 모멘텀 없는(wo) 점수, ETTm1·Ridership(Occupancy)은 모멘텀 있는(w) 점수를 읽는다.",
    [\[2\] 발췌. 파일 자체(`AffinityScores/`)는 저장소에 없다.]),
)

#gallery(links: "",
  cell("gal-s2",
    panel("Residual_Prediction.py", "2단계 · 잔차 릿지",
      code-panel(read(src + "Residual_Prediction.py"), ((99, 110),),
        marks: ((101, 105, 3),),
        badges: ("101": 3))),
    "출력이 과제 수만큼인 다중 출력 릿지. 과제마다 독립된 릿지 하나씩이다.",
    [\[2\] `ETAP/Residual_Prediction.py`. 발췌.]),
  cell("gal-sel",
    panel("group_selection.py", "그룹 선택 · 분기한정",
      code-panel(read(src + "group_selection.py"), ((10, 41),),
        marks: ((12, 25, 4),),
        badges: ("19": 4))),
    "모든 과제가 덮이면, 과제마다 가장 좋은 그룹의 예측 이득을 골라 평균한다(L16–19). 그룹 수는 'B 이하'다(L40).",
    [\[2\] `ETAP/group_selection.py`. 발췌.]),
)

#wide[
  #table(columns: 6, stroke: none, align: left,
    table.header([*마커*], [*부품*], [*그림 \[1\]*], [*본문*], [*코드 \[2\]*], [*대조*]),
    table.hline(),
    [#text(fill: C1)[*1*]], [친화도 점수], [Fig 1 왼쪽 "White Box"], [§3.1 식 3–7], [`chem_affinity.py` L697–748, `Baseline_Prediction.py` L77–85], [*다르다* — 아래 참조],
    [#text(fill: C2)[*2*]], [1단계 매핑], [Fig 1 "Non-linear transformation (B-Splines)"], [§3.2 식 8–9, B.2], [`Baseline_Prediction.py` L1097–1116], [*다르다* — 매듭 수 상한],
    [#text(fill: C3)[*3*]], [2단계 잔차], [Fig 1 "Regularized group-based regression"], [§3.2 식 10–12], [`Residual_Prediction.py` L99–110], [일치(과제별 릿지는 본문에 없음)],
    [#text(fill: C4)[*4*]], [그룹 선택], [—], [§3.3, Standley 외 \[5\]에서 빌림], [`group_selection.py` L10–41], [일치],
  )
]

그룹 점수 함수(식 7), 스플라인 차수와 릿지 α의 격자, 분기한정 탐색의 목적식(식 2)은 본문과 코드가 깨끗하게 맞는다. 어긋나는 데는 이렇다.

- *모멘텀 항은 기본값이 꺼져 있다.* 식 4–5의 βv 항은 `w_momentum` 플래그로만 켜지는데, CelebA·Chemical·Ridership 스크립트의 기본값이 모두 `False`다(#link(gh + "chemical_scripts/affinity_score_calculation.py#L1018")[Chemical L1018]). 예측 단계가 실제로 읽는 점수 파일 이름을 보면 #ev("gal-files")[CelebA와 Chemical은 모멘텀 없이, ETTm1과 Ridership은 모멘텀을 넣어] 계산한 것이다. 데이터셋마다 다른 식을 썼다는 뜻인데 논문에는 이 구분이 없다.
- *ETTm1에서는 손실로 나누지 않는다.* 식 5의 분모 L#sub[j]가 #ev("gal-ettm1")[ETTm1 구현에서는 주석 처리돼 있고] 학습률로만 나눈다. 저장되는 파일 이름에도 `wo_loss`가 붙는다. 반대로 TensorFlow 구현들은 식 5에 없는 학습률 나눗셈을 하나 더 한다(L748). 학습률을 반감하는 스케줄에서는 눈금이 달라지는 선택이다.
- *ETTm1의 과제별 기울기는 누적되는 것으로 보인다.* 과제마다 `backward()`를 한 뒤 `param.grad`를 복사하는데(L232–234), 그다음 지우는 것은 `self.model`이 아니라 복제본 `tmp_model`에 묶인 옵티마이저의 기울기다(L219, L236). PyTorch에서는 `.grad`가 지워지지 않으면 더해지므로, k번째 과제의 "기울기"는 1번부터 k번 과제 기울기의 *합* 이 된다. 직접 돌려 보지는 않았고, 이 함수가 논문의 ETTm1 숫자를 만든 바로 그 코드인지도 저장소만으로는 확인할 수 없다.
- *매듭 수 상한이 다르다.* 부록 B.2는 "√|G#sub[train]|까지"라고 적는데, 코드는 2부터 √(학습 (그룹, 과제) 쌍 수) + 9 직전까지 훑는다(L1102–1106). 학습 그룹 10개면 쌍이 수십 개라 상한이 대략 열다섯 개 안팎이 된다.
- *잔차 모델은 과제마다 따로다.* 식 11은 f#sub[residual]\(u#sub[G]) 하나로 적혀 있어 과제 정보가 어디로 들어가는지 알 수 없었는데, 코드는 `MultiOutputRegressor(Ridge())`로 과제마다 독립 릿지를 둔다. 그룹에 없는 과제 칸의 잔차(0)도 그대로 학습 목표에 들어간다.#footnote[α 탐색 범위도 1단계(0.001–1)와 달리 10#super[−6]–10#super[2]다(L102, 주석은 "10^6까지"라 적혀 있다). 부록 B.2는 "비슷한 범위"라고 한다.]

#critp[
  🤔 *재현에 필요한 파일이 저장소에 없다.* 예측·잔차·선택 스크립트가 읽는 `PredData/`\(학습·테스트 그룹의 실제 이득), `AffinityScores/`\(친화도 점수 행렬), `RESULTS/`가 모두 빠져 있다. 데이터는 Chemical 분할과 Ridership 원자료뿐이다. 그러니 Table 3–4의 숫자를 다시 내려면 STL·MTL 학습을 전부 새로 돌려야 한다. 1단계 스크립트의 기본 모델도 B-스플라인 릿지가 아니라 KNN으로 설정돼 있다(#link(gh + "ETAP/Baseline_Prediction.py#L1428")[L1428]).]

== 3. Results

=== 3.1 친화도 점수는 실제 이득을 얼마나 따라가나?

#wide-fig("fig-corr", "imgs/corr.png", "친화도와 이득 예측의 상관",
  "왼쪽은 쌍별 점수, 오른쪽은 그룹 이득 예측. 두 단계 모두 ETAP가 가장 높다.",
  [Table 2와 Table 3 \[1\]의 숫자로 리뷰어가 그림. 막대 끝은 보고된 ± 표준편차.])

#lead[그래서 #ev("fig-corr")[왼쪽 그림]\(쌍별 점수)이 보여 주는 것은,]

- ETAP 점수와 쌍별 실제 이득의 상관은 CelebA *0.32*, ETTm1 *0.47*, Chemical *0.40*, Ridership *0.36*. TAG는 0.16, 0.43, 0.33, 0.10이다.
- GRAD-TAE \[7\]는 ETTm1(−0.27)과 Ridership(−0.22)에서 *음의 상관* 이다.#footnote[원 논문 \[7\]은 이 방법을 Grad-TAG라 부른다. ETAP 논문은 GRAD-TAE라고 적는다.]
- ETAP의 표준편차는 0.00–0.03으로 작다. 시간 평균이 점수를 안정시킨다는 주장(식 6)과 맞는다.

#critp[
  🤔 *본문 서술이 표와 반대다.* 표 아래 문단은 "TAG achieves higher correlation"이라 쓰고 ETAP는 "comparable"하다고 한다. 표 2는 네 데이터셋 모두 ETAP가 높다고 말한다. 원고가 고쳐지기 전 문장이 남은 것으로 보인다.]

#wowp[
  🤯 그렇다면 더 이상한 일이 생긴다. ETAP 점수는 TAG 점수의 1차 근사인데, 근사가 원본보다 실제 이득을 더 잘 따라간다. 1차 근사가 미리 가 보기의 잡음(배치 하나짜리 forward)을 걸러 주는 덕일 수도 있고, 2.3에서 본 대로 데이터셋마다 모멘텀·정규화 처리가 달라서일 수도 있다. 논문은 이 역전을 설명하지 않는다. 절대값으로도 0.3–0.5는 높은 상관이 아니다. 그래서 2단계 보정이 필요하다는 것이 저자들의 논리다.]

=== 3.2 그룹 이득은 얼마나 잘 맞히나?

#lead[그래서 오른쪽 그림(그룹 이득)이 보여 주는 것은,]

- 학습 그룹 *5개* 만으로 ETAP는 0.41, 0.77, 0.40, 0.68. MTGNet은 *10개* 를 써도 0.22, 0.54, 0.34, 0.61로 ETAP의 5개에 못 미친다.
- TAG 점수만으로 그룹 이득을 예측하면 0.10, 0.47, 0.05, 0.15다. 쌍별 점수를 그룹으로 평균하는 것만으로는 부족하다는 뜻이다.
- R²로 보면 차이가 더 크다(Figure 2). MTGNet은 학습 그룹이 적을 때 R²가 큰 음수까지 떨어지는데(CelebA 축은 −10까지), ETAP는 모든 크기에서 양수다.

두 단계가 각각 얼마나 보태는지도 부록에 있다. 잔차 보정(2단계)은 상관을 *0.01–0.14* 올린다(Table 7: CelebA 0.31 → 0.45, Chemical 0.36 → 0.50, ETTm1 0.84 → 0.85). 1단계의 비선형성은 ETTm1에서 가장 크게 효과를 본다. 아핀 변환이면 상관 0.45, B-스플라인이면 *0.84* 다(Table 8).

저자들의 이전 방법(Ayman 외 2023 \[8\])과의 비교는 결이 다르다. 학습 그룹 5개에서는 ETAP가 크게 앞서지만(Chemical R² 0.15 대 −0.84), Chemical에서 그룹이 10개, 20개로 늘면 R²는 이전 방법이 더 높다(0.48 대 0.36, 0.56 대 0.39). 상관은 같다. 이득은 "적은 데이터"에서 나온다.

#critp[
  🤔 *같은 설정의 숫자가 표마다 다르다.* Table 3은 Ridership에서 ETAP의 |G#sub[train]| = 5, 10 상관을 0.68, 0.74로 적는데, 잔차 보정 실험인 Table 7의 Ridership 행은 10과 15이고 10에서 0.71이다. Table 7에는 Ridership의 5가 아예 없다(Figure 3의 Ridership 축도 10에서 시작한다). ETTm1 10도 Table 3은 0.84 ± 0.0, Table 7의 최종값은 0.85 ± 0.02다. 실행이 서로 다른 것일 텐데, 어느 쪽이 본문 주장을 받치는 숫자인지 표만으로는 알 수 없다.]

=== 3.3 예측으로 고른 그룹을 실제로 학습하면 더 나은가?

결국 중요한 건 이 질문이다. #ev("fig-t4")[결과]부터 보자. 각 방법의 예측으로 그룹을 B = 2, 3, 4개 골라 실제로 학습하고 총손실을 잰다. 기준은 실제 이득으로 고른 *정답 그룹(Optimal)* 이다.

#wide-fig("fig-t4", "imgs/table4.png", "정답 그룹 대비 총손실 초과",
  "ETAP(파란 선)가 대체로 정답에 가장 가깝지만, 여러 칸에서 차이가 오차 막대 안에 있다.",
  [Table 4 \[1\](|G#sub[train]| = 10)의 총손실로 리뷰어가 (방법 − Optimal) / Optimal을 계산해 그림. 오차 막대는 보고된 표준편차를 같은 비율로 환산.])

#lead[그래서 이 그림이 보여 주는 것은,]

- ETAP는 12칸 중 *10칸* 에서 비교 방법 중 손실이 가장 낮고, 정답 대비 초과분은 *1.0–5.5%* 다.
- TAG가 ETAP보다 낮은 칸이 둘 있다. CelebA B = 2(49.67 대 49.92)와 Ridership B = 2(17.50 대 17.77).
- ETTm1과 Chemical 여섯 칸에서 ETAP와 TAG의 차이는 *0.01–0.12* 로, ETAP 자신의 표준편차(0.05–0.12) 안이다. 차이가 뚜렷한 곳은 CelebA와 Ridership의 B = 3, 4다(0.48–0.66).
- 그룹 하나로 다 학습하는 경우(Naive MTL)와 비교하면 ETAP 4그룹이 ETTm1에서 4.20 → *3.89*, Ridership에서 18.95 → *17.59* 다(Table 10).#footnote[본문은 이걸 PCGrad \[9\] 대비 "최대 7.4%"라 적는데, 7.4%는 Naive MTL(4.20) 대비다. PCGrad(4.19) 대비로는 7.2%다. Ridership의 6.6%는 PCGrad(18.84) 대비가 맞다. Chemical에서는 ETAP 4그룹(4.83)이 Naive MTL(4.83)과 같다.]

#crit[
  🤔 *"consistently"는 표보다 센 말이다.* 본문은 ETAP가 일관되게 TAG와 MTGNet을 앞선다고 하지만, 위처럼 TAG가 두 칸에서 이기고 여섯 칸은 표준편차 안이다. 부록에 TAG 대 ETAP의 유의성 검정(Table 12)이 있긴 한데, 그 검정은 *예측 정확도* 에 대한 것이지 그룹 선택 후 총손실에 대한 것이 아니다.

  *최적화하는 값과 보고하는 값이 다르다.* 선택 코드가 최대화하는 것은 과제별 *상대* 이득의 평균인데(#ev("gal-sel")[L16–19]), 표가 보고하는 것은 *절대* 총손실이다. 그 흔적이 Chemical에 보인다. 그룹 수는 "B 이하"라 B가 커질수록 고를 수 있는 해가 늘어나는데도, 정답 그룹의 총손실이 4.56 → 4.52 → *4.67* 로 B = 4에서 오히려 나빠지고, 네 방법 모두 B = 4가 B = 2보다 나쁘다. 상대 이득을 최대화하면 손실이 작은 과제의 몇 % 개선이 손실이 큰 과제의 절대 개선을 이길 수 있다. 어느 쪽이 목표인지에 따라 "정답"이 달라진다.
]

=== 3.4 속도는?

#fig("fig-rt", "imgs/runtime.png", "친화도 점수 계산 시간",
  "forward가 비싼 곳일수록 절약이 크다. Chemical처럼 모델이 작으면 9%에 그친다.",
  [Figure 4 \[1\]의 막대 값으로 리뷰어가 그림. TAG 시간을 100으로 맞춤.])

#lead[그래서 이 그림이 보여 주는 것은,]

- 같은 하드웨어(RTX A5000 두 장)에서 점수 계산 시간이 CelebA 4.69 → *2.51시간*, ETTm1 6.88 → *2.02시간*, Chemical 1.4 → *1.27분*, Ridership 3.88 → *1.42시간* 이다.
- 이 시간에는 점수 계산과 *전체 MTL 학습* 이 함께 들어 있다. 점수가 없는 평범한 MTL 학습 시간은 그림에 없다.
- 절약은 TAG의 미리 가 보기 forward가 차지하던 몫이다. 2.3의 코드에서 보듯 TAG와 ETAP 모두 과제별 backward를 n번 하므로, 그 비용은 둘 다 그대로 남는다.

#critp[
  🤔 *"추가 계산이 없다"는 말의 범위.* 식 3 아래 문단은 과제별 기울기가 "표준 역전파에서 이미 계산된다"고 하지만, 보통의 MTL은 손실을 더한 뒤 backward를 *한 번* 한다. 과제별 기울기를 따로 얻으려면 공유 인코더에 대해 backward가 n번 필요하고, 공개 코드도 그렇게 한다(L699–700). 그러니 정확한 표현은 "과제별 기울기를 구하는 MTL 학습 위에서는 추가 계산이 거의 없다"다. 부록 D.1 본문에도 작은 혼동이 있다. "CelebA에서 TAG는 6.88시간"이라 쓰지만, 그림에서 6.88은 ETTm1의 값이고 CelebA는 4.69다. 46%라는 절감률은 4.69로 계산해야 나온다.]

ETAP의 전체 비용에는 점수 계산 말고도 STL 모델 n개와 학습 그룹 MTL 모델 5–10개가 들어간다. 데이터 기반 방법과 비교할 때 저자들이 "비용"을 학습 그룹 수로 세는 이유이고, 이 기준에서 ETAP는 MTGNet과 같은 비용으로 더 정확하다. Linear Surrogate \[6\]와 같은 학습 그룹 수(21–37개)로 비교해도 상관과 부호 맞히기 F1 모두 앞선다(Table 9: ETTm1 F1 0.18 → *0.31*, CelebA 상관 0.49 → *0.57*).

== 4. Conclusion

"싼 화이트박스 점수에 비싼 정답 몇 개를 얹는다"는 설계가 깔끔한 논문이다. 학습 그룹 다섯 개로 MTGNet의 열 개보다 잘 맞히는 결과는 실무에서 바로 쓸 만해 보인다. 그리고 그 점수의 정체가 TAG 미리 가 보기의 1차 근사라는 것이 코드에서 드러나는 순간, 왜 빨라졌는지가 한눈에 보인다.

열어 두고 싶은 질문 몇 가지.

- *근사가 원본을 이기는 이유.* 표 2에서 ETAP 점수가 TAG 점수보다 실제 이득과 더 잘 맞는다. 같은 모멘텀·정규화 설정에서 TAG와 ETAP를 나란히 계산한 비교가 있어야, 이게 선형화의 효과인지 설정 차이의 효과인지 가릴 수 있다. 그 전에 ETTm1의 기울기 누적 문제부터 확인해야 한다.
- *테스트셋을 몇 번 쓰는가.* 이득(식 1)은 테스트셋 손실로 정의되고, 예측기는 학습 그룹의 그 값으로 학습하며, 그룹 선택의 성과도 같은 테스트셋의 총손실로 잰다. 데이터 샘플 기준으로는 예측기가 테스트셋을 본 셈이다. 별도의 검증셋으로 이득을 재고 테스트셋은 마지막에 한 번만 쓰는 설정에서도 순위가 유지되는지 궁금하다.
- *무엇을 최적화할 것인가.* 상대 이득의 평균을 최대화하는 선택이 절대 총손실로 평가될 때 Chemical처럼 B가 늘수록 나빠질 수 있다. 목적식과 평가 지표를 맞춘 실험, 혹은 둘을 다 보고한 표가 있으면 좋겠다.

Ridership 데이터와 Chemical 분할은 공개돼 있으니, Chemical에서 TAG와 ETAP 점수를 같은 설정으로 다시 계산해 표 2의 역전이 남는지 직접 보고 싶다. 결과가 나오면 따로 글을 쓸 생각이다.

읽어 주셔서 감사하다. 틀린 곳이나 더 볼 만한 각도가 있으면 알려 주시면 좋겠다.

== References

+ Ayman A, Mukhopadhyay A, Laszka A. #link("https://arxiv.org/abs/2602.18591v1")[Ensemble Prediction of Task Affinity for Efficient Multi-Task Learning]. ICLR 2026. arXiv:2602.18591 v1. — 이 글이 다루는 논문
+ #link("https://github.com/aronlaszka/ETAP")[aronlaszka/ETAP] — 공식 구현, 커밋 `7fa3769`\(2026-03-10). 라이선스 표시 없음(`LICENSE` 파일도, README의 언급도 없다)
+ Fifty C, Amid E, Zhao Z, Yu T, Anil R, Finn C. #link("https://arxiv.org/abs/2109.04617")[Efficiently Identifying Task Groupings for Multi-Task Learning]. NeurIPS 2021. — TAG
+ Song X, Zheng S, Cao W, Yu J, Bian J. #link("https://proceedings.neurips.cc/paper_files/paper/2022/hash/f50f282a3093d36471008b045bd478af-Abstract-Conference.html")[Efficient and Effective Multi-task Grouping via Meta Learning on Task Combinations]. NeurIPS 2022. — MTGNet
+ Standley T, Zamir A, Chen D, Guibas L, Malik J, Savarese S. #link("https://arxiv.org/abs/1905.07553")[Which Tasks Should Be Learned Together in Multi-task Learning?]. ICML 2020. — HOA와 분기한정 탐색
+ Li D, Nguyen HL, Zhang HR. #link("https://arxiv.org/abs/2303.14582")[Identification of Negative Transfers in Multitask Learning Using Surrogate Models]. TMLR 2023. — Linear Surrogate
+ Li D, Sharma A, Zhang HR. #link("https://arxiv.org/abs/2409.06091")[Scalable Multitask Learning Using Gradient-based Estimation of Task Affinity]. KDD 2024. — GRAD-TAE(원 논문의 이름은 Grad-TAG)
+ Ayman A, Mukhopadhyay A, Laszka A. #link("https://arxiv.org/abs/2310.16241")[Task Grouping for Automated Multi-Task Machine Learning via Task Affinity Prediction]. arXiv:2310.16241, 2023. — 저자들의 이전 방법
+ Yu T, Kumar S, Gupta A, Levine S, Hausman K, Finn C. #link("https://arxiv.org/abs/2001.06782")[Gradient Surgery for Multi-Task Learning]. NeurIPS 2020. — PCGrad

코드 패널은 \[2\]의 파일에서 인용한 줄만 원래 줄 번호로 남긴 발췌본이며, 출처와 사정은 #link("code/NOTICE.txt")[NOTICE]에 적어 두었다.

_Format modeled on #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[Ramith Hettiarachchi's ESM-2 review]._

#review-scripts()
