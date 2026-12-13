#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "ForkMerge (Mitigating Negative Transfer in Auxiliary-Task Learning)")

#let src = "code/"
#let C1 = rgb("#cf3f37")
#let C2 = rgb("#8b5a8f")
#let C3 = rgb("#b9760c")
#let C4 = rgb("#2d6bb3")

= ForkMerge (Mitigating Negative Transfer in Auxiliary-Task Learning)

_ForkMerge: Mitigating Negative Transfer in Auxiliary-Task Learning_

2026-12-13 작성. Junguang Jiang, Baixu Chen, Junwei Pan, Ximei Wang, Dapeng Liu, Jie Jiang, Mingsheng Long (칭화대 · Tencent). NeurIPS 2023. #link("https://arxiv.org/abs/2301.12618v3")[arXiv:2301.12618 v3] · #link("https://openreview.net/forum?id=vZHk1QlBQW")[OpenReview].

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문·표·부록은 arXiv *v3*\(2023-11-16) HTML 전문을 2026-12-13에 읽었다. 이 판의 라이선스는 arXiv 기본 배포 허락(non-exclusive distribution)이라 CC가 아니다. 그래서 *논문 그림은 한 장도 옮기지 않았다.* 이 글의 그림은 전부 논문의 서술과 표 숫자로 내가 다시 그린 것이다. 코드 대조 기준은 #link("https://github.com/thuml/ForkMerge/tree/develop")[thuml/ForkMerge] \[2\]의 `develop` 브랜치 `37fd2ef`\(2023-12-30, MIT)다. `main`에는 README와 LICENSE뿐이고 구현은 `develop`에만 있다.
])

#versions(
  ("v1 · 2023-01-30", "제목이 Overcoming Negative Transfer in Multi-Task Learning이었다"),
  ("v2 · 2023-05-24", "개정"),
  ("v3 · 2023-11-16", "NeurIPS 2023 게재판. 제목이 Auxiliary-Task Learning으로 바뀜. 이 글의 기준"),
)

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - 보조 과제를 동일 가중치로 붙이면 DomainNet 과제 쌍 *30개 중 23개* 에서 오히려 타깃 성능이 떨어진다. 저자들은 이 음전이를 가중치로 피할 수 있는 *약한* 것과 피할 수 없는 *강한* 것으로 나눈다.
  - 원인 분석의 결론은 "기울기 충돌이 범인은 아니다"다. 범인은 학습 분포와 타깃 테스트 분포의 *차이* 이고, 그렇다면 가중치는 검증 성능을 직접 보고 골라야 한다.
  - ForkMerge는 모델을 *두 가지* 로 갈라 Δt 동안 따로 학습시킨 뒤, 둘을 잇는 선 위에서 검증 성능이 가장 좋은 점(λ ∈ \{0, 0.2, …, 1\})으로 합친다. DomainNet에서 Δm *+2.00%*, 동일 가중치는 *−9.62%*, 기울기 조작 계열 최선(CAGrad)은 *−7.35%*.
  - NYUv2 Δm *+4.03%*\(가지 3개면 *+4.59%*), AliExpress *+1.30%*, CIFAR-10 오류율 *13.1%*\(λ 격자 탐색 13.8%). 강한 음전이인 Quickdraw에서는 정확도가 STL과 *소수 첫째 자리까지 같은 73.0* 이다 — 보조 과제를 꺼 버린 것이다.
  - 표를 다시 계산하면 AliExpress 표의 Δm *세 줄* 이 자기 행과 맞지 않는다. 다만 셋 다 *베이스라인에 유리한* 쪽으로 틀렸다. 코드에서는 가지를 구간 끝 가중치가 아니라 *지금까지의 최고 검증 체크포인트* 로 합친다는 것, NYUv2 공개 스크립트의 병합 주기가 논문(10에폭)의 *세 배* 라는 것이 나왔다.
])

== 1. Introduction

=== 1.1 보조 과제가 오히려 해칠 때

보조 과제 학습(Auxiliary-Task Learning, ATL)은 관심 있는 과제 하나(타깃)를 잘하려고 관련된 다른 과제(보조)를 함께 학습시키는 방법이다. 추천에서 구매 예측을 위해 클릭 예측을 같이 배우거나, 라벨이 적을 때 회전 예측 같은 자기지도 과제를 붙이는 식이다.

문제는 이게 자주 역효과를 낸다는 점이다. 논문의 #ev("fig-dn")[DomainNet 표]에서 Quickdraw를 타깃으로 나머지 다섯 도메인을 동일 가중치로 붙이면 정확도가 73.0%에서 *50.8%* 로, *22.2%p* 떨어진다. 저자들은 GPT-4 기술 보고서의 사례까지 든다 — RLHF 후처리가 객관식 과제의 거의 절반에서 성능을 깎았다는 것이다.

이걸 음전이(negative transfer)라 부르고, 이를 막으려는 방법은 이미 많다. 그런데 *왜* 생기는지는 정말 알고 있을까?

=== 1.2 배경: 기울기를 고칠 것인가, 가중치를 고를 것인가

기존 해법은 크게 두 줄기다.

- *기울기 조작* — 과제 기울기끼리 방향이 부딪히면(코사인 유사도 < 0) 그게 문제라고 보고, 충돌하는 성분을 잘라내거나(PCGrad \[3\]) 보조 기울기를 유사도로 거른다(GCS \[4\]). 최적화가 어렵다는 진단이다.
- *가중치 탐색* — 보조 과제의 손실 가중치 λ를 타깃의 검증 성능이 좋아지는 쪽으로 직접 맞춘다. Auto-λ \[5\]가 대표적인데, 기울기 *한 스텝* 앞을 내다보고 메타 학습으로 λ를 고친다.

ForkMerge는 둘째 줄기에 서되, "한 스텝"을 "Δt 스텝"으로 늘리고 그 계산을 *모델 보간* 으로 바꾼다. 왜 그래도 되는지가 이 논문의 핵심 아이디어다.

#callout("✏️", kind: "define", [
  *전이 이득(Transfer Gain, TG)* — 보조 과제를 붙여 학습한 모델의 타깃 성능에서 타깃만 학습한 모델(STL)의 성능을 뺀 값. 음수면 음전이다. 저자들은 이를 둘로 나눈다. *약한 음전이(WNT)* 는 어떤 λ에서는 TG < 0이지만 더 작은 λ를 고르면 피할 수 있는 경우, *강한 음전이(SNT)* 는 λ > 0인 어떤 값을 골라도 TG < 0인 경우다. 앞쪽은 가중치 조정 문제고, 뒤쪽은 보조 과제를 *끄는* 것 말고는 답이 없다.
])

#fig("fig-wnt", "imgs/wnt_snt.png", "약한 음전이와 강한 음전이",
  "λ를 키울 때 TG가 그리는 두 가지 모양.",
  [개념도. 논문 \[1\] 정의 3.2·3.3과 Figure 1, 3b의 서술을 바탕으로 리뷰어가 그림. 곡선은 데이터가 아니다.])

=== 1.3 이 논문이 하는 일

- *진단* — DomainNet \[7\] 위에서 음전이를 두 관점으로 쪼갠다
  - 최적화: 기울기 충돌과 TG의 상관을 본다 → *상관이 약하다*
  - 일반화: 학습 분포와 테스트 분포의 차이를 신뢰도 점수 차(CSD)로 잰다 → *음전이와 같이 움직인다*
- *방법* — ForkMerge
  - 가지 2개 → Δt마다 검증셋으로 λ 탐색 → 병합
  - 보조 과제가 K개면 가지 K+1개, 혹은 가지치기로 B개
- *실험* — 네 벤치마크, 비교 방법 15개
  - NYUv2(장면 이해 3과제) Δm *+4.03%*
  - DomainNet(6도메인, 이미지 약 *60만 장*, 345클래스) Δm *+2.00%*
  - AliExpress(추천, 레코드 *1억 개* 이상) Δm *+1.30%*
  - CIFAR-10 · SVHN 반지도 학습 Δm *+46.3%*

== 2. Method

=== 2.1 기울기가 부딪히면 음전이가 생기나?

#crit-note[🤔 이 실험은 한 스텝짜리다. 한 스텝 뒤의 TG는 잡음이 크고, 저자들 스스로 §4.1에서 "한 스텝 근사는 잡음이 크다"는 이유로 Δt 스텝을 택한다. 그러니 Finding 1은 "한 스텝 수준에서 충돌과 TG는 상관이 약하다"까지가 정확한 범위다.]
저자들의 첫 실험은 간단하다. ImageNet으로 사전학습한 ResNet-18을 타깃(Painting 또는 Quickdraw)만으로 25K 반복 학습한 뒤, 같은 출발점에서 *한 스텝만* 서로 다른 미니배치로 다중 과제 경사하강을 한다. 스텝마다 타깃·보조 기울기의 코사인 유사도와 그 한 스텝이 만든 TG를 찍어 3차 다항식으로 맞춘다.

결과는 예상과 반대다. 기울기가 거의 같은 방향일 때 오히려 음전이가 더 세기도 하고, 충돌하는 쪽이 꼭 나쁘지도 않다.#footnote[부록 B.1에 따르면 대부분의 미니배치에서 두 기울기는 거의 직교한다(코사인 ≈ 0). 크게 같은 방향이거나 크게 반대인 경우는 드물다. 그러니 "충돌"이 일어나는 빈도 자체가 낮다.] 저자들은 보조 과제를 *L2 정규화* 로 바꿔 같은 실험을 반복한다. 가중치 감쇠는 타깃 기울기와 늘 부딪히지만 다들 알다시피 일반화에 도움이 된다. 충돌은 정규화처럼 작동할 수 있다는 것이 첫 번째 결론(Finding 1)이다.


=== 2.2 그럼 무엇이 음전이를 만드나?

λ를 바꾸면 모델이 맞추는 *데이터 분포* 가 바뀐다는 관찰에서 출발한다. λ = 0이면 타깃 분포만, λ = 1이면 둘을 반씩 섞은 분포다. 식으로는 각 샘플이 확률 λ/(1+λ)로 보조에서, 나머지 확률로 타깃에서 오는 베르누이 혼합이다.

그 혼합 분포가 타깃 *테스트* 분포와 얼마나 다른지를 신뢰도 점수 차(CSD)로 잰다.#footnote[*CSD* — 테스트 데이터에서 모델의 최대 클래스 신뢰도가 평균적으로 얼마나 낮은지를 1에서 뺀 값. 분포가 벌어지면 모델이 덜 확신하게 된다는 관찰(Ovadia 외 등)에 기댄 대리 지표다.] Painting에서는 λ가 커질 때 CSD가 처음엔 줄다가 다시 늘고, TG도 양수였다가 음수가 된다. Quickdraw에서는 CSD가 계속 늘고 TG는 내내 음수다. 즉 보조 과제가 학습 분포를 테스트 분포 *쪽으로* 끌어당기면 이득, *반대쪽으로* 밀면 손해라는 것이 두 번째 결론(Finding 2)이다.

이 두 결론을 이으면 처방이 나온다. 충돌을 고칠 필요는 없고, λ를 *타깃 검증 성능* 을 직접 보며 고르면 된다. 문제는 그 비용이다.

=== 2.3 분포를 섞는 대신 모델을 섞자 (Enter ForkMerge)

한 스텝만 보면 λ가 업데이트에 *선형* 으로 들어간다는 게 열쇠다. 추론의 사슬은 이렇다.

+ 한 스텝 업데이트는 θ#sub[t+1]\(λ) = θ#sub[t] − η(g#sub[tgt] + λ g#sub[aux]) 이다.
+ 이건 "타깃만으로 한 스텝 간 모델" θ#super[(0)]과 "타깃+보조로 한 스텝 간 모델" θ#super[(1)]을 *직선으로 이은 것* 과 정확히 같다: θ#sub[t+1]\(λ) = (1−λ)θ#super[(0)] + λθ#super[(1)]. 부록 A.1의 증명은 두 줄이다.
+ 그러니 λ를 고르는 문제는 *두 모델 사이의 보간 계수* 를 고르는 문제가 된다. 학습을 λ마다 다시 할 필요가 없다.
+ 한 스텝은 잡음이 크고 검증셋에 과적합하기 쉬우니, 두 가지를 *Δt 스텝* 동안 따로 굴린 뒤 보간한다. 이때부터는 정확한 등식이 아니라 근사다.

#wide[
  #html.elem("div", attrs: (class: "decode"))[
    $ #text(fill: C3)[$lambda^*$] = arg max_lambda #text(fill: C3)[$hat(cal(P))$] ( (1 - lambda) #text(fill: C2)[$theta_(t + Delta t)^((0))$] + lambda #text(fill: C4)[$theta_(t + Delta t)^((1))$] ) $
    #html.elem("div", attrs: (class: "chips"))[
      #html.elem("div", attrs: (class: "chip c-amb"))[#html.elem("b")[λ\*, P̂] 검증셋 성능 P̂를 최대로 만드는 보간 계수. 실험에서는 0, 0.2, …, 1 여섯 점을 격자로 훑는다(부록 A.1). 0이면 보조를 버리고, 1이면 공동학습 쪽을 그대로 쓴다.]
      #html.elem("div", attrs: (class: "chip c-red"))[#html.elem("b")[θ#super[(0)]] 타깃 손실만으로 Δt 스텝 학습한 가지. "보조 과제가 없었다면"의 대조군 역할.]
      #html.elem("div", attrs: (class: "chip c-blu"))[#html.elem("b")[θ#super[(1)]] 타깃과 보조를 함께(λ = 1) Δt 스텝 학습한 가지.]
      #html.elem("div", attrs: (class: "chip c-grn"))[#html.elem("b")[Δt] 병합 주기. NYUv2 10에폭, DomainNet 12.5K 반복, CIFAR-10·SVHN 10K 반복. 데이터셋마다 검증셋으로 골랐다(부록 A.1, C).]
    ]
  ]
]

전체 흐름은 #ev("fig-pipe")[네 단계]다.

+ #mk(1) 보조 과제가 여럿이면, 각 보조 과제를 타깃과 짧게 같이 학습시켜 검증 성능으로 순위를 매기고 위쪽 몇 개만 남긴다(가지치기).
+ #mk(2) 현재 모델 θ#sub[t]를 가지로 복제해 Δt 동안 #hl(2)[따로 학습시킨다].
+ #mk(3) 가지들을 잇는 #hl(3)[보간 계수를 검증셋으로 탐색한다].
+ #mk(4) 고른 계수로 #hl(4)[파라미터를 합치고, 모든 가지를 그 값으로 맞춘 뒤] 2로 돌아간다.

#wide-fig-mn("fig-pipe", "imgs/pipeline.png", "ForkMerge 학습 파이프라인",
  "가지를 나눠 따로 학습시키고, 검증셋이 고른 비율로 다시 합친다. 손글씨는 공개 코드에서 확인한 것.",
  [논문 \[1\] Figure 4와 Algorithm 1·3의 서술을 바탕으로 리뷰어가 다시 그림(원 그림은 재사용 허락이 없다). 줄 번호는 \[2\] `auxiliary_domain_image_recognition/forkmerge.py` @ `37fd2ef`.])

*학습* — 실험마다 백본이 다르다. NYUv2는 ResNet-50 DeepLabV3+(200에폭, Adam), DomainNet은 ResNet-101(50K 반복, SGD, 학습률은 \{0.003, 0.01, 0.03\}에서 탐색), AliExpress는 ESMM, 반지도 학습은 Wide ResNet-28-2다. *평가* — 지표가 과제마다 달라서 STL 대비 과제별 상대 개선의 평균인 Δm을 쓴다.

=== 2.4 보조 과제가 여럿이면?

K개를 하나로 섞어 보조 과제 하나로 취급해도 대부분 잘 된다고 저자들은 말한다. 더 짜내고 싶으면 가지를 K+1개로 늘린다. 하나는 타깃만, 나머지 K개는 타깃 + 보조 하나씩. 같은 한 스텝 선형성 논리로 이번엔 K+1개 모델의 볼록 결합 계수를 찾는다.

비용이 O(K)라 가지치기와 탐욕 탐색이 붙는다. 가지치기는 과제 묶기 연구 \[6\]의 조기 종료 근사에서 빌려 온 생각이다. 탐욕 탐색(Algorithm 3)은 가지를 검증 성능 순으로 줄 세운 뒤, 1등을 계수 1로 고정하고 2등부터 하나씩 \[0, 상한\] 범위에서 격자 탐색해 붙여 나간다. 상한은 "지금까지 고른 계수들의 평균"이다. #ev("gal-code")[코드]가 이걸 *글자 그대로* 구현한다 — `upper_bound = sum(lambda_dict.values()) / (i + 1)`.

=== 2.5 그림·본문·코드는 어떻게 이어지나

#gallery(links: "a-load>a-best",
  cell("gal-code",
    panel("forkmerge.py", "@37fd2ef · DomainNet",
      code-panel(read(src + "forkmerge_domainnet.py"), ((268, 275), (277, 313)),
        marks: ((270, 275, 2), (283, 306, 3), (310, 313, 4)),
        badges: ("272": 2, "287": 3, "310": 4),
        anchors: ("273": "a-load"))),
    "ForkMerge 주 루프. 가지 학습(2), 탐욕 λ 탐색(3), 병합·동기화(4).",
    [\[2\] MIT. 표시는 리뷰어가 덧붙임.]),
  cell("gal-best",
    panel("forkmerge.py", "Trainer · 최고 체크포인트",
      code-panel(read(src + "forkmerge_domainnet.py"), ((96, 102), (157, 161)),
        marks: ((99, 102, 2), (157, 158, 2)),
        badges: ("100": 2),
        anchors: ("157": "a-best"))),
    "가지가 합쳐지기 전에 불러오는 것은 '지금까지 검증 최고'인 체크포인트다.",
    [\[2\] MIT. 화살표는 L273의 호출이 L157의 정의로 가는 길.]),
)

#gallery(
  cell("gal-rank",
    panel("forkmerge.py", "가지치기 · 순위 매기기",
      code-panel(read(src + "forkmerge_domainnet.py"), ((227, 241), (243, 246), (250, 254)),
        marks: ((231, 246, 1), (250, 254, 1)),
        badges: ("231": 1))),
    "보조 과제마다 따로 공동학습해 순위를 매긴 뒤, 상위 k개로 가지를 만든다.",
    [\[2\] MIT.]),
  cell("gal-sampler",
    panel("forkmerge.py", "λ가 실제로 구현되는 방식",
      code-panel(read(src + "forkmerge_domainnet.py"), ((68, 73), (121, 123)),
        marks: ((69, 69, 2), (72, 72, 2)),
        badges: ("69": 2))),
    "손실에 λ를 곱하지 않고, 반복마다 과제 하나를 가중치에 비례한 확률로 뽑는다.",
    [\[2\] MIT.]),
)

#wide[
  #table(columns: 6, stroke: none, align: left,
    table.header([*마커*], [*부품*], [*그림*], [*본문*], [*코드 (`forkmerge.py`)*], [*대조*]),
    table.hline(),
    [#text(fill: C1)[*1*]], [가지치기·순위], [—], [§4.2 "early merge 뒤 상위 K′개만"], [L231–241, L250–254], [*다르다* — 아래 참조],
    [#text(fill: C2)[*2*]], [가지별 독립 학습], [Fig 4 두 줄기], [Alg 1 "independent update"], [L270–275], [*다르다* — 최고 체크포인트],
    [#text(fill: C3)[*3*]], [λ 탐색], [Fig 4 "search"], [부록 A.1 격자 \{0,…,1\}, Alg 3 탐욕], [L283–306, 기본값 L381], [*일치*],
    [#text(fill: C4)[*4*]], [병합·동기화], [Fig 4 "merge"], [Alg 1 "synchronize"], [L27–39, L310–313], [일치(파라미터만)],
  )
]

코드와 논문이 깨끗하게 맞는 자리도 많다. 격자 \{0, 0.2, 0.4, 0.6, 0.8, 1.0\}이 `--alphas` 기본값(L381)이고, 병합 주기 12.5K 반복이 `--epoch_step 5` × `-i 2500`이며, 총 50K 반복이 `--epochs 20` × 2500이다. 탐욕 탐색의 상한 식도 한 글자 다르지 않다.

#wow[
  🤯 λ가 코드에서 구현되는 방식이 특히 좋았다. #ev("gal-sampler")[DomainNet 코드]는 손실에 λ를 곱하지 않는다. 반복마다 과제 *하나* 를 가중치에 비례한 확률로 뽑아 그 배치로만 학습한다. 타깃 가중치는 1, 보조 k개는 각 1/k라서, 보조를 쓰는 가지에서는 어떤 k든 *보조가 뽑힐 확률이 정확히 1/2* 이 된다. 이건 §3.2가 λ = 1일 때 적은 베르누이 혼합(확률 λ/(1+λ) = 1/2)과 같은 값이다. 분석의 수식이 그대로 데이터 로더가 됐다.
]

그런데 대조에서 어긋나는 데가 셋, 논문에 없는 세부가 둘 나왔다.

- *가지치기 방식이 다르다.* §4.2는 보조 과제마다 가지를 하나씩 만들고 "첫 병합 뒤 Λ#sub[k] = 0인 가지를 잘라 상위 K′개만 남긴다"고 적는다. 코드는 병합 전에 보조 과제마다 따로 1에폭씩 공동학습해 #ev("gal-rank")[검증 정확도로 줄을 세우고]\(L231–246), 상위 0개·3개·5개를 *누적한 묶음* 으로 가지 셋을 만든다(L250–254). 보조 과제 하나당 가지가 아니라 §4.2 끝의 일반형(식 13), 즉 사람이 설계한 묶음 쪽이다.
- *가지가 합쳐지는 것은 θ#sub[t+Δt]가 아니다.* Algorithm 1은 Δt 동안 학습한 *끝* 의 가중치를 합친다. 코드는 매 에폭 검증해서 그때까지 최고였던 체크포인트를 저장하고(L99–102), #ev("gal-best")[병합 직전에 그걸 다시 불러온다]\(L273). `best_acc1`은 구간이 바뀌어도 초기화되지 않으므로, 새 구간의 다섯 에폭이 모두 예전 최고에 못 미치면 *이전 구간의* 체크포인트가 병합에 들어갈 수도 있다. 사실상 가지마다 조기 종료가 붙어 있는 셈이다.
- *옵티마이저 상태는 합치지 않는다.* 가지마다 `Trainer`가 자기 SGD(모멘텀)와 코사인 스케줄러를 갖고, 병합은 `load_state_dict`로 파라미터와 BN 통계만 덮어쓴다. 모멘텀 버퍼는 각자 자기 궤적에서 온 것을 그대로 들고 다음 구간으로 간다. 논문에는 이 선택이 나오지 않는다.
- *NYUv2 공개 스크립트는 30에폭마다 합친다.* `forkmerge_nyuv2.sh`의 세 줄 모두 `--epoch_step 30`인데, 부록 C.2는 "10에폭마다"라고 적는다. 200에폭 기준으로 병합 횟수가 7번 대 20번이다.#footnote[NYUv2 쪽은 최종 모델을 고르는 방식도 다르다. 병합마다 검증 개선량이 최고였던 병합 모델을 저장해 두고(`forkmerge_nyuv2.py` L416–418), 끝나면 *마지막* 이 아니라 그 모델을 불러와 테스트한다(L425). DomainNet 쪽은 마지막 병합 모델을 그대로 테스트한다(L318).]
- *README와 스크립트가 다른 설정을 가리킨다.* README는 "Table 2를 재현하려면 `--topk 0 5`"라고 하는데, 함께 배포되는 `forkmerge.sh`는 `--topk`를 넘기지 않아 기본값 `[0, 3, 5]`, 즉 *가지 3개* 로 돈다. 그러면 Table 2의 ForkMerge(B = 2)가 아니라 ForkMerge‡ 쪽 설정이다. 저장소도 develop 브랜치에 "버그가 있을 수 있다"는 경고를 달아 두었다.

== 3. Results

=== 3.1 음전이가 심한 곳에서 정말 피하나? (DomainNet)

DomainNet은 같은 345개 클래스를 여섯 화풍(클립아트, 인포그래픽, 회화, 퀵드로, 사진, 스케치)으로 모은 데이터다. 하나를 타깃으로, 나머지 다섯을 보조로 쓴다. 검증셋이 따로 없어서 원래 테스트셋의 절반을 검증셋으로 떼어 썼다.

#wide-fig-mn("fig-dn", "imgs/domainnet.png", "DomainNet 도메인별 STL 대비 정확도 차",
  "15개 방법 중 Post-train과 ForkMerge만 STL 위에 있고, ForkMerge만 모든 도메인에서 STL 이상이다.",
  [Table 2 \[1\]의 정확도로 리뷰어가 그림. 왼쪽은 도메인별 정확도 차(%p), 오른쪽은 인쇄된 정확도로 다시 계산한 Δm. 15개 중 5개만 표시.])

#lead[그래서 DomainNet 그림이 보여 주는 것은,]

- 음전이가 *기본값* 이다. Post-train과 ForkMerge를 뺀 13개 방법이 전부 Δm 음수다(−7.18%–−18.8%). 기울기 조작 계열 최선인 CAGrad도 *−7.35%*.
- 범인은 거의 Quickdraw 하나다. 다른 화풍과 너무 달라서 붙이기만 하면 *16–34%p* 가 빠진다(가장 덜 빠지는 GCS −16.4, 가장 많이 빠지는 NashMTL −33.5). 강한 음전이의 교과서적 사례다.
- ForkMerge는 Quickdraw에서 *73.0* 으로 STL과 같다. λ를 0으로 골라 보조 과제를 꺼 버린 것이다. 나머지 다섯 도메인에서는 *+0.6–+2.3%p* 를 번다.
- Δm은 *+2.00%*. 인쇄된 정확도로 다시 계산하면 +1.96%다. 소수 첫째 자리로 반올림된 값에서 나온 차이라 문제는 아니다.

#crit[
  🤔 Post-train(모든 과제로 사전학습한 뒤 타깃만으로 미세조정)이 *+1.07%* 로 바짝 붙는다. 저자들도 "강한 베이스라인"이라 인정한다. ForkMerge와의 차이는 Δm으로 0.9%p, 도메인별로는 Quickdraw에서 같고 나머지에서 0.4–1.2%p다. 표에 시드 반복이나 표준편차가 없어서, 이 차이가 시드 하나의 잡음보다 큰지는 표만으로 판단할 수 없다.
]

=== 3.2 음전이가 약한 곳에서는? (NYUv2)

NYUv2는 분할·깊이·표면 법선 세 과제다. 각 과제를 차례로 타깃 삼고 나머지 둘을 보조로 쓴다. 여기는 음전이가 약하다. EW에서도 분할과 깊이는 오르고 법선만 떨어진다(평균 각도 오차 22.82 → 24.14).

- ForkMerge Δm *+4.03%*. 다음으로 좋은 IMTL이 *+2.10%*, Post-train *+1.49%*, Auto-λ *+1.17%* 다.#footnote[NYUv2의 Δm은 과제 안에서 지표를 먼저 평균하고 과제끼리 다시 평균한다. 아홉 지표를 그냥 평균하면 EW가 +0.30%가 아니라 *−1.80%*, ForkMerge는 +3.66%가 된다. 순위는 바뀌지 않는다. 표의 Δm은 앞쪽 방식으로 모두 재현된다.]
- 세 과제를 *모두* STL보다 낫게 만든 건 ForkMerge뿐이다. 법선 평균 오차 22.18, 분할 mIoU 53.67(STL 51.42), 깊이 절대오차 38.91(STL 41.74).
- 부록 D.4는 과제 가중치 27가지 조합을 격자로 다 돌려 본다. 다른 방법들은 그 조합들이 그리는 파레토 경계 *위* 의 한 점에 불과하고, ForkMerge만 경계 *바깥* 으로 나간다. 고정 가중치로는 닿을 수 없는 점이라는 뜻이다.

=== 3.3 가지를 늘리면 얼마나 더 좋아지나?

#fig("fig-br", "imgs/branches.png", "가지 수에 따른 Δm",
  "가지를 늘리면 Δm은 오르지만, 가지 하나가 벌어 오는 몫은 줄어든다.",
  [Table 4 \[1\](DomainNet)의 Δm과 Δm/(B−1)로 리뷰어가 그림.])

#lead[그래서 이 그림이 보여 주는 것은,]

- 가지 2 → 3 → 4 → 6에서 DomainNet Δm이 *2.0 → 3.0 → 3.3 → 3.6%* 로 오른다. NYUv2도 가지 3개에서 4.03 → *4.59%* 다.
- 하지만 늘어난 가지 하나당 몫은 *2.0 → 1.5 → 1.1 → 0.7%* 로 준다. 저자들도 정확히 이 점을 들어 가지치기를 권한다.

수확 체감 자체는 당연하다. 문제는 그 가지들이 공짜가 아니라는 데 있다.

=== 3.4 비용은?

부록 D.2는 비용을 O(B)로 적고, NYUv2 학습 시간을 비교한 그림 한 장(Figure 10)으로 "대부분의 방법보다 더 걸리지 않는다"고 결론짓는다. 기울기 조작 방법들도 과제마다 역전파를 하니 O(K)라는 논리다.

코드로 세어 보면 그림이 좀 더 구체적이 된다. 공개된 DomainNet 스크립트(`--topk` 기본값 \[0, 3, 5\])는

- 순위 매기기: 보조 과제 5개 × 1에폭 = *5에폭*
- 가지 학습: 가지 3개 × 20에폭 = *60에폭*
- λ 탐색: 병합 4번 × (가지 수 − 1) × 6점 = 병합마다 검증셋 전체 *12번* 평가

를 쓴다. 에폭(2,500 반복) 단위로 STL의 20에폭 대비 *약 3.25배* 의 학습이고, 검증 평가는 따로다. README가 말하는 `--topk 0 5`로 돌려도 순위 매기기 루프는 그대로 돌아서 5 + 40 = 45에폭, *약 2.25배* 다.

#crit[
  🤔 그러니 ForkMerge와 단일 모델 방법들을 같은 줄에 놓으면 *계산량이 같지 않은 비교* 가 된다. 저자들이 이걸 모르는 건 아니다. 부록 D.5에서 EW의 배치를 8에서 32로 키워 "가지 = 큰 배치" 해석을 반박하고(Δm 0.30 → 0.55%, ForkMerge‡ 4.59%), 반지도 학습 표에는 λ 격자 탐색(Grid Search) 행을 따로 둔다. 다만 *같은 계산량의 Auto-λ* 나, *같은 검증셋 사용량의 격자 탐색 + 체크포인트 선택* 같은 대조군은 없다.
]

=== 3.5 다른 데이터, 다른 백본에서도 되나?

추천(AliExpress)과 반지도 학습(CIFAR-10, SVHN), 그리고 ViT 백본까지 결과가 이어진다. 비교가 가장 흥미로운 상대는 Auto-λ다. 같은 "검증셋으로 λ를 고른다"는 생각을 한 스텝 메타 학습으로 푸는 방법이라, ForkMerge의 "Δt 스텝 + 모델 보간"이 정확히 무엇을 더하는지 보여 준다.

#wide[
  #table(columns: 6, stroke: none, align: left,
    table.header([*Δm (%)*], [*NYUv2*], [*DomainNet R-101*], [*DomainNet ViT-B*], [*AliExpress*], [*CIFAR-10·SVHN*]),
    table.hline(),
    [EW], [0.30], [−9.62], [5.90], [−0.39], [30.7],
    [Auto-λ], [1.17], [−7.18], [6.62 (재계산 *6.26*)], [0.19], [41.0],
    [Post-train], [1.49], [1.07], [0.51], [0.14], [30.4],
    [λ 격자 탐색], [—], [—], [—], [—], [42.3],
    [*ForkMerge*], [*4.03*], [*2.00*], [*8.97*], [—], [—],
    [*ForkMerge‡*], [*4.59*], [*3.0* (B = 3)], [—], [*1.30*], [*46.3*],
  )
]

#lead[그래서 이 표가 보여 주는 것은,]

- 다섯 열 모두 ForkMerge가 1위다. Auto-λ와의 격차는 NYUv2 *2.9%p*, DomainNet *9.2%p*, AliExpress *1.1%p*.
- DomainNet에서 Auto-λ가 −7.18%에 머무는 건 Quickdraw에서 *56.3%* 로 STL보다 16.7%p 떨어지기 때문이다. 한 스텝 앞만 보는 추정으로는 강한 음전이를 끄지 못한다는 저자들의 주장(부록 A.1의 Δt 논증)과 들어맞는다.
- ViT 열은 조심해서 읽어야 한다. ImageNet-21K로 사전학습한 ViT-Base의 STL이 ResNet-101의 STL보다 *여섯 도메인 모두에서* 낮다(평균 68.0 대 69.8). 기준이 약해진 만큼 모든 방법의 Δm이 부풀고, EW조차 +5.90%가 된다.

#fig("fig-t5", "imgs/table5_check.png", "AliExpress 표의 Δm 재계산",
  "15줄 중 12줄은 다시 계산해도 그대로 나오는데, 세 줄이 자기 행과 맞지 않는다.",
  [Table 5 \[1\]의 시나리오별 AUC 여덟 개로 리뷰어가 Δm을 다시 계산해 그림.])

표를 다시 계산하다가 어긋나는 데를 넷 찾았다.

#crit[
  🤔 *AliExpress 표(Table 5)의 세 줄.* GCS 행의 AUC 여덟 개와 평균이 NashMTL 행과 *숫자 하나 다르지 않다*. 그런데 Δm은 GCS −0.49%, NashMTL −1.00%로 다르다. 같은 숫자로 계산하면 둘 다 −1.00%다. 한 행이 다른 행의 복사본으로 들어간 것이다. OL\_AUX와 ARML은 평균 AUC(0.7947, 0.7949)가 STL(0.7963)보다 *낮은데* Δm이 *+0.54%, +0.55%* 로 인쇄돼 있다. 행에서 계산하면 −0.21%, −0.20%다.

  *ViT 표(Table 12)의 Auto-λ.* 인쇄값 6.62%, 행에서 계산하면 6.26%다. 숫자 순서가 바뀐 오타로 보인다.

  넷 모두 *베이스라인을 실제보다 좋게* 보이게 하는 쪽이다. 그러니 ForkMerge의 우위를 부풀린 오류는 아니고, 오히려 바로잡으면 격차가 조금 더 벌어진다. 다른 표(DomainNet, NYUv2, Table 4, AliExpress MMoE 판)의 Δm은 모두 반올림 범위 안에서 재현된다. 본문 참조도 두 군데 어긋난다. §5.1은 음전이 행렬을 "Figure 6(a)"라 부르지만 그 그림은 Figure 5이고, §5.3은 AliExpress 결과를 "Table 6"이라 부르지만 Table 5다.
]

== 4. Conclusion

진단에서 처방까지 이어지는 논리가 깔끔한 논문이다. "충돌이 아니라 분포 차이가 문제"라는 진단이 "그러니 검증 성능으로 λ를 골라라"로, 한 스텝 선형성이 "그러니 λ 탐색은 모델 보간과 같다"로 이어진다. 그리고 Quickdraw에서 STL과 똑같은 73.0이 나오는 순간, 이 방법이 하는 일이 한눈에 보인다 — 해로운 보조 과제를 *끈다*.

열어 두고 싶은 질문 몇 가지.

- *이득은 보조 과제에서 오는가, 병합 자체에서 오는가.* 같은 출발점에서 갈라진 모델을 평균하면 그것만으로 일반화가 좋아진다는 건 Model Soups \[8\] 같은 연구가 보여 준 사실이다. 그렇다면 *타깃만으로 학습한 가지 두 개* (시드만 다르게)를 같은 주기로 합치는 대조군이 필요하다. 그게 STL보다 낫다면 ForkMerge 이득의 일부는 보조 과제가 아니라 주기적 가중치 평균의 몫이다. 논문에는 이 실험이 없다.
- *검증셋을 몇 번 쓰는가.* 코드를 따라가면 DomainNet 한 번 학습에 검증셋이 가지별 매 에폭 체크포인트 선택, 병합마다 12번의 λ 평가, 보조 과제 순위 매기기에 쓰이고, 논문 쪽에서는 학습률과 Δt 선택에도 쓰인다. 게다가 그 검증셋은 원래 *테스트셋의 절반* 이라 테스트와 분포가 같다. Finding 2가 "테스트 분포에 가까워지면 이득"이라면, 테스트와 같은 분포를 자주 들여다보는 것 자체가 방법의 핵심 지렛대이기도 하다. 비교 방법들에게 같은 검증셋 예산을 줬을 때 격차가 얼마나 남는지가 궁금하다.
- *한 시드의 표.* 주요 표에는 표준편차가 없다. NYUv2 학습 곡선(부록 D.3)만 시드 5개로 그렸다. DomainNet에서 Post-train과의 0.9%p가 시드 분산보다 큰지는 아직 모른다.

배포된 develop 코드로 Quickdraw 한 도메인만 `--topk 0 5`로 돌려 λ가 정말 매번 0으로 가는지, 그리고 위의 "타깃 두 가지" 대조군이 어떻게 나오는지 직접 보고 싶다. GPU를 구하면 따로 글을 쓸 생각이다.

읽어 주셔서 감사하다. 틀린 곳이나 더 볼 만한 각도가 있으면 알려 주시면 좋겠다.

== References

+ Jiang J, Chen B, Pan J, Wang X, Liu D, Jiang J, Long M. #link("https://arxiv.org/abs/2301.12618v3")[ForkMerge: Mitigating Negative Transfer in Auxiliary-Task Learning]. NeurIPS 2023 (#link("https://doi.org/10.52202/075280-1322")[10.52202/075280-1322]). arXiv:2301.12618 v3. — 이 글이 다루는 논문
+ #link("https://github.com/thuml/ForkMerge/tree/develop")[thuml/ForkMerge] — 공식 구현, `develop` 브랜치 커밋 `37fd2ef`\(2023-12-30), MIT
+ Yu T, Kumar S, Gupta A, Levine S, Hausman K, Finn C. #link("https://arxiv.org/abs/2001.06782")[Gradient Surgery for Multi-Task Learning]. NeurIPS 2020. — PCGrad, 논문의 \[79\]
+ Du Y, Czarnecki WM, Jayakumar SM, Farajtabar M, Pascanu R, Lakshminarayanan B. #link("https://arxiv.org/abs/1812.02224")[Adapting Auxiliary Losses Using Gradient Similarity]. arXiv:1812.02224, 2018. — GCS, 논문의 \[15\]
+ Liu S, James S, Davison AJ, Johns E. #link("https://arxiv.org/abs/2202.03091")[Auto-Lambda: Disentangling Dynamic Task Relationships]. TMLR 2022. — 논문의 \[43\]
+ Fifty C, Amid E, Zhao Z, Yu T, Anil R, Finn C. #link("https://arxiv.org/abs/2109.04617")[Efficiently Identifying Task Groupings for Multi-Task Learning]. NeurIPS 2021. — 가지치기의 조기 종료 근사가 온 곳, 논문의 \[71\]
+ Peng X, Bai Q, Xia X, Huang Z, Saenko K, Wang B. #link("https://arxiv.org/abs/1812.01754")[Moment Matching for Multi-Source Domain Adaptation]. ICCV 2019. — DomainNet, 논문의 \[61\]
+ Wortsman M #emph[et al.] #link("https://arxiv.org/abs/2203.05482")[Model soups: averaging weights of multiple fine-tuned models improves accuracy without increasing inference time]. ICML 2022. — 논문이 인용하지 않은, 결론의 질문을 위한 참고

코드 발췌는 \[2\]의 MIT 라이선스를 따르며 사본을 #link("code/LICENSE.txt")[함께 둔다].

_Format modeled on #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[Ramith Hettiarachchi's ESM-2 review]._

#review-scripts()
