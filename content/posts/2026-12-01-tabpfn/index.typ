#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "TabPFN v2 (Accurate predictions on small data with a tabular foundation model)")

#let src = "code/"
#let C1 = rgb("#cf3f37")
#let C2 = rgb("#8b5a8f")
#let C3 = rgb("#b9760c")
#let C4 = rgb("#2d6bb3")

= TabPFN v2 (Accurate predictions on small data with a tabular foundation model)

_Accurate predictions on small data with a tabular foundation model_

2026-12-01 작성. Hollmann, Müller, Purucker, Krishnakumar, Körfer, Hoo, Schirrmeister, Hutter. #link("https://doi.org/10.1038/s41586-024-08328-6")[Nature 637, 319–326 (2025)], 2025-01-08 온라인 게재, CC BY 4.0.

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문과 수치는 nature.com의 HTML 전문(Version of record, 2025-01-08)에서, 그림은 같은 페이지의 그림 전용 페이지에서 2026-12-01에 캡처했다. 원래는 PDF를 400%로 키워 찍는데, 이번 작업 환경의 브라우저에서는 PDF 뷰어가 스크롤되지 않아 HTML 판으로 대신했다. 논문이 CC BY 4.0이라 원본 그림에 직접 손글씨 주석을 달았다. 코드 대조 기준은 게재 당일의 #link("https://github.com/PriorLabs/TabPFN/tree/2e6c002a2e96c7f7a652d10b60ad1b36cd38e974")[PriorLabs/TabPFN] \[7\] 커밋 `2e6c002a`\(패키지 2.0.0, 2025-01-08)다.
])

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - 합성 표 약 *1억 3천만 개* 로 한 번 사전학습한 트랜스포머가, 새 표를 받으면 *forward 한 번* 으로 학습과 예측을 끝낸다. 대상은 *10,000행, 500특성* 까지의 표다.
  - 분류 데이터셋 *29개* 에서 기본 설정이 평균 *2.8초* 만에 *4시간* 튜닝한 CatBoost, XGBoost, LightGBM을 모두 앞선다. 정규화 ROC AUC로 *0.939* 대 *0.822*\(튜닝한 CatBoost)다.
  - 핵심 구조는 *셀 단위 토큰* 과 *행·열을 번갈아 보는 어텐션* 12층이다. 테스트 행은 학습 행만 보기 때문에 학습 표를 한 번 캐시해 두면 CPU 추론이 약 *300배* 빨라진다.
  - 같은 표의 원래 ROC AUC 평균으로 보면 TabPFN 기본값과 CatBoost 기본값의 차이는 *0.016* 이다. 그림 4a의 정규화 축에서는 *0.187* 로, *약 12배* 넓어 보인다.
  - 사전학습 데이터를 만드는 생성기 코드는 공개되지 않았다. 공개된 추론 코드와 논문을 맞대 보면 *세 군데* 가 어긋난다. 앙상블 크기, 이상치 처리, 그리고 행 지문 특성이다. 마지막은 실행마다 값이 바뀌던 문제가 공개 *2주 뒤* 에 고쳐졌지만, 논문의 '정규분포 난수'와 코드의 '행 해시'라는 차이는 지금도 그대로다.
])

== 1. Introduction

=== 1.1 표 데이터는 아직 나무의 영역이다

이미지와 글은 딥러닝이 가져갔지만 표는 아니었다. 행이 샘플이고 열이 특성인 평범한 스프레드시트에서는 지난 20년 동안 그래디언트 부스팅 트리(XGBoost, LightGBM, CatBoost)가 제일 강했다. 열마다 단위도 분포도 다르고, 결측값과 쓸모없는 열과 이상치가 섞여 있어서 신경망이 다루기 까다롭기 때문이다 \[4\].

그리고 표는 작다. 논문은 openml.org의 데이터셋 중 *76%* 가 10,000행 미만이라고 적는다.#footnote[작으니 데이터셋마다 모델을 새로 학습하는 수밖에 없고, 학습할 때마다 하이퍼파라미터 튜닝이 따라붙는다. 이 논문의 기준선들은 데이터셋 하나에 *4시간* 씩 랜덤 서치를 받았다.] 작은 데이터셋 수천 개가 각자 자기 모델을 처음부터 다시 배우는 구조다.#footnote[게재 같은 날 Nature에 실린 해설 \[9\]도 이 점을 짚는다. 해설을 쓴 McElfresh는 Peer review information에 이 논문의 심사위원으로 이름이 올라 있다.]

그렇다면 질문은 이렇게 된다. *데이터셋마다 모델을 학습하는 대신, '학습하는 방법' 자체를 한 번 학습해 둘 수는 없을까?*

=== 1.2 배경: 데이터셋 하나를 입력 하나로

보통의 지도학습은 데이터셋 하나에서 파라미터를 고친다. 샘플을 보고, 손실을 재고, Adam으로 가중치를 갱신하고, 끝나면 테스트 샘플을 넣는다.

TabPFN은 축을 하나 올린다. *데이터셋 전체가 입력 하나* 다. 학습 행($X_"train", y_"train"$)과 답이 가려진 테스트 행($X_"test"$)을 한꺼번에 넣으면, 트랜스포머가 문맥 안에서(in-context learning) 테스트 행의 답을 내놓는다. 가중치는 이때 바뀌지 않는다. 언어 모델이 프롬프트의 예시 몇 개를 보고 패턴을 따라 하는 것과 같은 원리를, 숫자 표에 적용한 셈이다.

#callout("✏️", kind: "define", [
  *PFN(Prior-data Fitted Network)* — 사전분포(prior)에서 뽑은 가짜 데이터셋들로 학습해서, 그 사전분포 아래의 *베이즈 사후예측분포* 를 forward 한 번으로 흉내 내도록 만든 네트워크 \[3\]. 사전분포를 잘 고르면, 학습이 끝난 네트워크가 곧 그 사전분포에 맞춘 학습 알고리즘이 된다.
])

이 논문은 2022년의 첫 TabPFN \[2\]을 잇는다. 그때는 분류만, 학습 행 *1,000개*, 특성 *100개*, 결측값 없는 수치 특성까지만 다뤘다(v1 공개 코드에도 특성 상한 100이 적혀 있다. `v1.0.0` 태그 `transformer_prediction_interface.py` L143). 이번 판은 회귀, 범주형 특성, 결측값을 지원하고 표 크기를 키웠다.

=== 1.3 이 논문이 하는 일

- *사전학습*
  - 인과 그래프로 합성 표를 생성: 모델당 약 *200만 스텝 × 배치 64 = 약 1억 3천만 개*#footnote[숫자가 논문 안에서도 셋이다. 본문은 약 1억, 그림 1 캡션은 1억 넘게, Methods는 약 1억 3천만. 여기서는 Methods를 따랐다. GPU도 본문은 RTX 2080, Methods는 RTX 2080 Ti다.]
    - 표 하나: 학습 행 최대 *2,048* + 검증 *128*, 특성 *1–160*, 7만 5천 칸 미만
  - 하드웨어: RTX 2080 Ti *8장* 한 노드에서 약 *2주*
- *평가*
  - 주 벤치마크: AutoML Benchmark 분류 *29개*, 회귀 *28개*\(AMLB *16* + OpenML-CTR23)
    - 조건: 10,000행, 500특성, 10클래스 이하
  - 추가: Grinsztajn 벤치마크 *22개*, TabZilla *102개*, Kaggle Tabular Playground *5개*
- *속도*
  - 4시간 튜닝한 기준선을 이기는 데 걸리는 시간 기준 *5,140배*\(분류), *3,000배*\(회귀)
- *부가 능력*
  - 밀도 추정, 합성 표본 생성, 행 임베딩, 파인튜닝

== 2. Method

=== 2.1 '학습하는 법'은 어떻게 학습하나?

학습 목표는 식 하나다. 이 식을 이해하면 나머지가 따라온다.

#html.elem("div", attrs: (class: "decode", style: "overflow-x: auto; max-width: 100%"))[
  $ cal(L)_"PFN" = bb(E)_(#text(fill: C1)[$(X_"test", y_"test") union D_"train" tilde.op p(D)$]) [ - log #text(fill: C4)[$q_theta$] (#text(fill: C3)[$y_"test"$] | X_"test", #text(fill: C2)[$D_"train"$]) ] $
  #html.elem("div", attrs: (class: "chips"))[
    #html.elem("div", attrs: (class: "chip c-red"))[#html.elem("b")[p(D)] 사전분포. 여기서는 2.2절의 합성 표 생성기다. 표 하나를 뽑아 행을 학습용과 테스트용으로 나눈다.]
    #html.elem("div", attrs: (class: "chip c-grn"))[#html.elem("b")[D#sub[train]] 문맥으로 주는 학습 행들. 답($y$)까지 보여 준다.]
    #html.elem("div", attrs: (class: "chip c-amb"))[#html.elem("b")[y#sub[test]] 가려 둔 테스트 행의 답. 네트워크는 이걸 맞혀야 한다.]
    #html.elem("div", attrs: (class: "chip c-blu"))[#html.elem("b")[q#sub[θ]] 트랜스포머가 내놓는 예측 분포. −log를 씌우면 교차 엔트로피, 즉 정답에 높은 확률을 줄수록 손실이 작다.]
  ]
  #hand[이 기댓값을 합성 표 약 1억 3천만 개로 근사한다. 실제 데이터는 한 장도 안 쓴다!]
]

#lead[여기서 추론의 사슬이 나온다.]

+ 손실은 *합성 표 전체에 대한 평균* 이다. 그래서 네트워크는 특정 표 하나가 아니라 "이 생성기에서 나올 법한 표라면 무엇이든" 잘 맞히도록 밀린다.
+ 그 평균을 최소화하는 예측 분포는 사전분포 $p(D)$ 아래의 *베이즈 사후예측분포* 다 \[3\]. 즉 다 배운 네트워크는 "이 생성기를 믿는 사람이라면 이렇게 예측하겠다"를 forward 한 번으로 내놓는다.
+ 그러니 *성능의 상한은 생성기가 정한다.* 실제 표가 생성기가 만드는 표와 닮을수록 잘 맞고, 닮지 않은 곳에서는 무너진다. 결측값 처리나 쓸모없는 특성 무시 같은 기술도 손으로 짠 규칙이 아니라 생성기가 그런 표를 섞어 넣었기 때문에 생긴다.

=== 2.2 무엇을 합성하나? (사전분포)

#wide-fig-mn("fig-prior", "imgs/fig2_annot.jpg",
  "TabPFN 사전분포 개요. 하이퍼파라미터 샘플링, 인과 그래프 구성과 연결 유형, 최종 합성 데이터셋. 리뷰어 손글씨 주석",
  "표 하나를 만드는 생성 과정. 빨간 상자 안이 공개되지 않은 부분이다.",
  [Hollmann et al. (2025) Fig. 2, #link("https://doi.org/10.1038/s41586-024-08328-6")[Nature] (#link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0]). HTML 판 캡처, 손글씨 주석: 리뷰어.])

#lead[그림 2의 생성 과정을 순서대로 풀면,]

+ *큰 손잡이부터 뽑는다.* 행 수, 특성 수, 그래프 노드 수, 복잡도. 노드 수는 로그 균등, 연결 밀도는 감마 분포에서 뽑는다.
+ *인과 그래프를 만든다.* 선호적 연결(preferential attachment)로 자라는 무작위 DAG다. 아예 떨어진 하위 그래프를 섞기도 하는데, 거기서 뽑은 특성은 타깃과 무관한 *쓸모없는 열* 이 된다.
+ *잡음을 흘려보낸다.* 뿌리 노드에 정규·균등 잡음을 넣고 간선을 따라 전파한다. 간선은 작은 신경망(활성화 함수 12가지 중 무작위), 결정 트리, 범주형으로 쪼개는 이산화 중 하나이고, 간선마다 가우시안 잡음이 더해진다.
+ *아무 노드에서나 읽는다.* 특성 노드(F)와 타깃 노드(T)를 무작위로 고르고, 그 노드의 중간값을 꺼낸다. 원인과 결과가 뒤섞인 표가 나온다.
+ *더럽힌다.* Kumaraswamy 왜곡, 구간화, 완전 무작위 결측(MCAR)을 섞는다.

#crit[🤔 이 생성기는 논문의 심장인데 코드가 없다. Code availability 절이 직접 적는다. 합성 사전학습 데이터를 만드는 코드는 모델과 함께 공개하지 않았다고. Methods에는 그래프 크기의 로그 균등 분포와 연결 확률의 감마 분포가 이름만 있고 *매개변수*($a, b, alpha, beta$)가 없다. 잡음 크기, 결측 비율, 비독립성 온도도 마찬가지다. 매개변수까지 적힌 건 특성 수의 베타 분포($k = 0.95, b = 8.0$) 하나다. 바깥 사람은 사전분포를 다시 뽑아 볼 수 없고, 사전분포를 바꿔 가며 무엇이 성능을 만드는지 실험할 수도 없다.]

분류 타깃은 범주형 노드에서 뽑고 클래스가 *최대 10개* 다. 그래서 TabPFN도 10클래스까지만 직접 다룬다.#footnote[더 많은 클래스는 one-vs-rest나 ECOC 같은 우회로를 쓰라고 Methods가 제안한다.] 생성 과정이 곧 능력의 경계가 되는 첫 번째 사례다.

=== 2.3 표를 어떻게 트랜스포머에 넣나? (Enter 2D attention)

트랜스포머는 *순서열* 을 받는다. 표는 2차원이다. v1은 행 하나를 통째로 토큰 하나로 만들었다. v2는 #ev("fig-tok")[셀을 토큰으로 바꿨다 ↗].

#wide-fig-mn("fig-tok", "imgs/chart_tokens.png",
  "v1의 행 토큰과 v2의 셀 묶음 토큰 비교도, 그리고 사전학습 때 본 표 크기와 평가한 표 크기 막대그래프",
  "토큰 단위가 바뀌어서, 학습 때 본 것보다 큰 표를 받을 수 있게 됐다.",
  [리뷰어가 \[1\] Methods와 \[2\], 그리고 두 판의 코드를 보고 그렸다.])

토큰을 셀 단위로 바꾸면 두 가지를 얻는다. 첫째, 같은 열의 셀끼리, 같은 행의 셀끼리 따로 어텐션할 수 있다. 둘째, 행 순서와 열 순서를 바꿔도 결과가 거의 같아지고, 그래서 *학습 때 본 것보다 큰 표* 에도 같은 가중치를 쓸 수 있다. 오른쪽 막대가 그 외삽의 크기다. 사전학습 표는 행 2,048, 특성 160이 상한이었는데 평가는 10,000행(학습 분할로는 9,000행), 500특성까지 넣는다.

그 셀 토큰이 지나가는 길이 그림 1b다.

#wide-fig("fig-arch", "imgs/fig1_annot.jpg",
  "TabPFN 개요와 구조도. a는 사전학습과 사용, b는 입력 표, 특성 어텐션, 샘플 어텐션, MLP, 예측 분포. 리뷰어가 번호 1–5와 손글씨 주석을 달았다",
  "같은 번호는 아래 표, 본문 구절, 코드 줄에서 같은 구성요소를 가리킨다.",
  [Hollmann et al. (2025) Fig. 1, #link("https://doi.org/10.1038/s41586-024-08328-6")[Nature] (#link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0]). HTML 판 캡처, 번호와 손글씨 주석: 리뷰어.])

_TabPFN 한 번의 forward_

+ #mk(1) *셀 인코딩.* 특성을 열마다 z-정규화하고 선형층 하나로 임베딩한다. 기본 모델은 특성 *2개* 를 한 토큰에 묶고, 칸마다 "결측인가"를 알리는 입력을 하나 더 붙인다. 타깃 열 $y$도 한 칸으로 들어가고, 테스트 행의 $y$ 칸은 비워 둔다.
+ #mk(2) *특성 어텐션.* 같은 행 안의 토큰끼리 본다. 한 샘플 안에서 특성들이 서로 관계를 맺는 단계다.
+ #mk(3) *샘플 어텐션.* 같은 열 안의 토큰끼리 본다. 학습 행끼리는 서로 보고, *테스트 행은 학습 행만* 본다. 테스트 행끼리는 서로를 못 본다.
+ #mk(4) *MLP* 까지가 한 층이다. 하위층마다 잔차를 더하고 LayerNorm을 건다. 이걸 *12번* 쌓는다.
+ #mk(5) *읽기.* 마지막 층에서 테스트 행의 *$y$ 칸* 표현만 꺼내 출력층에 넣는다. 회귀는 구간별 상수 분포(막대 분포), 분류는 로짓이다.

#lead[그래서 세 꼭짓점을 겹쳐 놓으면,]

#wide[#table(
  columns: 6,
  [*마커*], [*구성요소*], [*그림*], [*본문 (Methods)*], [*코드 (`2e6c002a`)*], [*출처 · 대조*],
  [#mk(1)], [셀 인코더], [b 입력 표], [Details on the neural architecture · 셀마다 표현, 특성 2개 묶음, 결측 표시], [`transformer.py:L499–505`, `loading.py:L332–370`], [셀 토큰은 \[3\]\[10\]에서 착안. 일치],
  [#mk(2)], [특성 어텐션], [1D feature attention], [같은 절 · 특성 어텐션이 먼저], [`layer.py:L332–339`, `L401–403`], [새 것. 일치],
  [#mk(3)], [샘플 어텐션], [1D sample attention], [같은 절 · 테스트는 학습만, 첫 K/V 재사용], [`layer.py:L344–379`, `multi_head_attention.py:L437–445`], [multi-query \[6\] 변형. 일치],
  [#mk(4)], [층 구성], [MLP, (12×)], [같은 절 · 하위층마다 잔차 + 반정밀도 LN], [`layer.py:L410–455`, `config.py:L50` (`nlayers = 12`)], [트랜스포머 인코더. 일치],
  [#mk(5)], [출력], [Predictions], [Regression details · 1/5,000 분위수 경계], [`transformer.py:L561`, `L614`, `L660–664`], [막대 분포는 PFN \[3\]. 일치],
  [—], [무작위 특성 임베딩], [*그림에 없음*], [같은 절 · 임베딩 1/4 크기 무작위 벡터를 선형 투영], [`transformer.py:L735–743`], [특성이 아니라 *특성 묶음* 마다],
)]

#mnote[✏️ 마지막 줄의 무작위 임베딩은, 값이 똑같은 두 열(예를 들어 순서만 다른 복제 열)을 모델이 구별할 수 있게 열마다 다른 꼬리표를 붙이는 장치다. 셀 토큰은 열 순서에 무관하게 만들었으니, 그대로 두면 "이게 몇 번째 열인지"를 알 길이 없다.]

아래 보조 패널들은 이 구조도를 본문과 실제 구현에 연결한다. 번호 위에 마우스를 올리면 같은 구성요소의 본문 구절과 코드 줄이 함께 강조되고, 점선 화살표는 파일 사이의 호출이다.

#gallery(
  links: "a-items>a-mqa",
  cell(
    "fig-text",
    panel("본문 (Methods)", "Nature, 2025-01-08", html.elem("div", attrs: (class: "textpanel"))[
      #mk(1) Details on the neural architecture: #hl(1)[범주형도 정수로 바꿔 특성마다 학습 행 기준으로 z-정규화하고, 단순한 선형 인코더로 임베딩한다.] 기본 모델을 포함한 여러 후보에서 #hl(1)[한 위치가 특성 두 개를 인코딩한다.] 결측이면 값은 0, 결측 표시 입력을 하나 더 둔다.

      #mk(2) #hl(2)[층마다 특성 어텐션이 먼저 오고], 각각 행 하나 안에서 따로 돈다.

      #mk(3) 그다음 #hl(3)[샘플 어텐션]. #hl(3)[테스트 샘플끼리는 서로 보지 못하고 학습 데이터만 본다.] 캐시를 줄이려고 테스트에서는 #hl(3)[첫 키와 값을 반복해서 쓴다.]

      #mk(4) #hl(4)[두 어텐션 뒤에 MLP], 각 하위층 뒤에 #hl(4)[잔차 덧셈과 반정밀도 LayerNorm].

      #mk(5) 회귀는 사전분포에서 뽑은 타깃의 #hl(5)[1/5,000 분위수를 칸 경계로] 쓰는 막대 분포.
    ]),
    "각 구성요소를 논문이 설명하는 방식",
    [Hollmann et al. (2025) Methods의 리뷰어 요약. 직접 인용은 없다.],
  ),
  cell(
    "fig-tf",
    panel("src/tabpfn/model/transformer.py", "@2e6c002a", code-panel(read(src + "transformer.py"),
      ((499, 505), (561, 561), (614, 614), (660, 664), (735, 743)),
      marks: ((499, 505, 1), (561, 561, 5), (614, 614, 1), (660, 664, 5)),
      badges: ("503": 1, "561": 5, "614": 1, "660": 5),
    )),
    "특성을 2개씩 묶고, y를 한 칸으로 붙이고, 마지막에 y 칸만 읽는다",
    [Prior Labs #link("https://github.com/PriorLabs/TabPFN/blob/2e6c002a2e96c7f7a652d10b60ad1b36cd38e974/src/tabpfn/model/transformer.py")[PriorLabs/TabPFN] (Prior Labs License 1.0, Apache 2.0 파생). 발췌·주석: 리뷰어.],
  ),
  cell(
    "fig-layer",
    panel("src/tabpfn/model/layer.py", "@2e6c002a", code-panel(read(src + "layer.py"),
      ((332, 339), (344, 379), (401, 403), (410, 412), (437, 437), (449, 455)),
      marks: ((332, 339, 2), (344, 379, 3), (401, 403, 2), (410, 412, 4), (437, 437, 4), (449, 455, 4)),
      badges: ("332": 2, "346": 3, "363": 3, "410": 4, "449": 4),
      anchors: ("356": "a-items"),
    )),
    "특성 → 샘플 → MLP 순서, 하위층마다 LayerNorm",
    [Prior Labs #link("https://github.com/PriorLabs/TabPFN/blob/2e6c002a2e96c7f7a652d10b60ad1b36cd38e974/src/tabpfn/model/layer.py")[PriorLabs/TabPFN] (Prior Labs License 1.0). 발췌·주석: 리뷰어.],
  ),
  cell(
    "fig-mqa",
    panel("src/tabpfn/model/multi_head_attention.py", "@2e6c002a", code-panel(read(src + "multi_head_attention.py"),
      ((437, 445),),
      marks: ((437, 445, 3),),
      badges: ("438": 3),
      anchors: ("438": "a-mqa"),
    )),
    "테스트 쪽은 첫 헤드의 K, V 하나를 모든 헤드에 복사한다",
    [Prior Labs #link("https://github.com/PriorLabs/TabPFN/blob/2e6c002a2e96c7f7a652d10b60ad1b36cd38e974/src/tabpfn/model/multi_head_attention.py")[PriorLabs/TabPFN] (Prior Labs License 1.0). 발췌·주석: 리뷰어.],
  ),
)

#mk(3)의 두 갈래가 코드에서 확연히 보인다. `layer.py:L346–358`은 테스트 행을 쿼리로, 학습 행을 키·값으로 넣고 `reuse_first_head_kv=True`를 건다. `L363–372`는 학습 행끼리 보는데, 이때는 헤드마다 자기 K, V를 쓰고 캐시에는 첫 헤드 것만 남긴다(`only_cache_first_head_kv=True`). 즉 학습 행은 서로를 여러 헤드로 보고, *테스트 행은 학습 행을 한 헤드 분량의 K, V로만 본다.* 본문의 "special variant of multi-query attention"이 정확히 이 비대칭이다.#footnote[이 비대칭 덕분에 학습 행의 표현은 테스트 행과 무관하게 정해진다. 그래서 학습 표를 한 번 돌려 캐시해 두고 테스트 행을 나중에 따로 넣는 fit/predict 분리가 가능하다. 캐시는 칸마다 K, V 한 쌍이다.]

#mk(5) 쪽에서 재미있는 건 `L561`이다. `y["main"][single_eval_pos_:] = torch.nan`. 테스트 행의 답을 넣는 칸을 *코드에서 직접 NaN으로 덮는다.* 주석이 "making sure no label leakage ever happens"다. 그 NaN은 결측 표시로 바뀌어 인코더에 들어가고, 모델은 "이 칸은 비어 있다"를 입력으로 받는다. 정답을 예측하는 자리가 곧 결측값을 처리하는 자리와 같은 메커니즘이다.

*Training:* RTX 2080 Ti 8장 노드 하나에서 약 2주. 학습률은 $[0.0001, 0.0005]$ 중 최종 손실이 가장 낮은 값을 썼다. 사전분포의 하이퍼파라미터는 GPU 한 장짜리 학습을 여러 번 돌려 *개발용 데이터셋* 에서 골랐고, 이 개발 셋은 평가 셋과 겹치지 않게 골랐다고 적는다.

*Evaluation:* 데이터셋마다 10번 반복(90/10 분할, OpenML이 정한 분할). 기준선은 5겹 교차검증 랜덤 서치로 30초에서 4시간까지 튜닝. 모든 방법이 CPU 8코어를 쓰고, TabPFN만 RTX 2080 Ti 한 장을 더 쓴다. 기준선에 GPU를 줘도 나아지지 않았다는 실험이 Extended Data Fig. 2d에 있다.

=== 2.4 실제로 돌릴 때는 무엇이 더 붙나?

#margin-img("imgs/fig1_annot.jpg", "그림 1 축소판(리뷰어 번호와 손글씨 주석)", [그림 1의 구조. 누르면 크게 보인다.])

여기까지가 #ev("fig-arch")[네트워크 ↗]다. 실제로 `TabPFNClassifier().fit(X, y).predict(X_test)`를 부르면 그 앞뒤로 꽤 많은 일이 일어난다. 논문은 이걸 "작은 앙상블"이라고 부른다. 같은 네트워크를 전처리만 달리해 여러 번 돌리고 평균을 낸다. 특성 순서 섞기, 클래스 라벨 섞기, 분위수 변환과 원본 열 복제, SVD 성분 덧붙이기, Yeo–Johnson 변환, 소프트맥스 온도 $T = 0.9$다.

공개 코드와 맞대 보면 이 단계에서 세 군데가 어긋난다.

#crit[🤔 *하나, 앙상블은 몇 개인가.* Methods 본문은 기본값이 분류 *4개*, 회귀 *8개* 의 앙상블이라고 적는다. 코드도 `classifier.py:L133`이 `n_estimators: int = 4`, 회귀기는 8이다. 그런데 기본 하이퍼파라미터를 정리한 Extended Data Table 5는 "설정당 평균 내는 예측 수" 칸에 분류·회귀 모두 *8* 을 적는다. 항목 이름이 달라 같은 양이 아닐 수도 있지만, 그렇다면 무엇을 8번 평균 내는지 논문 어디에도 설명이 없다. 코드의 기본값은 본문 쪽이다.]

#crit[🤔 *둘, 이상치는 지우나, 누르나.* Methods 본문은 평균에서 표준편차 *12배* 넘게 떨어진 값을 *제거한다(removed)* 고 적는다. Extended Data Table 5는 같은 12.0을 "그 위의 값은 *로그 스케일한다*"로 적는다. 코드는 표 쪽이다. `encoders.py:L160–161`은 경계 밖의 값을 지우지 않고, 경계에서 $log(1 + |x|)$ 이상은 못 넘어가게 *눌러 놓는다.* 경계는 학습 행의 평균 ± 12σ를 이상치를 한 번 빼고 다시 잰 값이고, 이 처리는 전처리 앙상블이 아니라 모델 인코더 안에서 일어난다. 그리고 분류에서만 켜진다(회귀 기본값은 표의 ∞, 코드의 `None`). 값이 사라지는 것과 경계 근처로 눌리는 것은 다른 처리다.]

세 번째가 가장 흥미롭다. 논문은 중복 행을 구별하려고 *고유 샘플 식별 특성* 을 하나 덧붙인다고 적고, 그 값은 *표준정규분포에서 뽑은 난수* 라고 설명한다. 코드를 열면 다르다.

#wide(panel("src/tabpfn/model/preprocessing.py", "@2e6c002a", code-panel(read(src + "model_preprocessing.py"),
  ((476, 479), (494, 523)),
  marks: ((478, 478, 1), (506, 508, 1)),
  badges: ("478": 1, "508": 1),
)))

#lead[코드가 실제로 하는 일은,]

- 지문은 난수가 아니라 *행의 바이트를 해시한 값* 이다(`L476–479`). 같은 행이 두 번 나오면 학습 쪽에서는 1을 더해 다시 해시해 서로 다른 값을 준다(`L512–521`).
- 해시 함수가 파이썬 내장 `hash()`다(`L478`). 이 함수는 바이트열에 대해 *프로세스마다 무작위 시드* 를 쓴다(`PYTHONHASHSEED`). 그래서 같은 데이터, 같은 `random_state`로 돌려도 *파이썬을 새로 띄우면 지문 열의 값이 바뀐다.* 위 로직을 그대로 옮겨 Python 3.13에서 `PYTHONHASHSEED=1`과 `=2`로 돌려 보니 학습 행 세 개의 지문이 $(0.589, 0.720, 0.655)$에서 $(0.612, 0.673, 0.081)$로 바뀌었다. 환경 변수를 안 주면 실행할 때마다 바뀐다.
- 테스트 쪽은 소금(salt)을 *두 번* 더한다(`L506`에서 한 번, `L508`에서 또 한 번). 학습 쪽은 한 번이다(`L513`). 그래서 학습 행과 글자까지 똑같은 테스트 행도 *학습 행과 다른 지문* 을 받는다. 위 실험(`PYTHONHASHSEED=1`)에서 학습 행 $(1, 2)$는 0.589, 같은 값의 테스트 행은 0.232였다.

#crit[🤯 첫 번째 문제는 공개 *2주 뒤* 에 고쳐졌다. 2025-01-22 커밋 #link("https://github.com/PriorLabs/TabPFN/commit/3f97bfe96f43daa5e640f73763019446ee240b21")[`3f97bfe9`]의 제목이 그대로 "fix: make fingerprint feature deterministic"이고, `hash()`를 SHA-256으로 바꿨다. 두 번째 소금은 그보다 훨씬 늦은 2026-02-12 커밋 #link("https://github.com/PriorLabs/TabPFN/commit/7ed86717")[`7ed86717`]에서야 사라졌다(제목은 무한 루프 수정이고, 무작위 소금도 이때 표 크기로 바뀌었다). 지금 코드에서는 테스트 행이 똑같은 학습 행의 첫 등장과 같은 지문을 받는다. 다만 어느 수정도 *난수가 아니라 해시* 라는 논문과의 차이는 건드리지 않았다. 즉 게재 시점에 공개된 패키지는 *같은 입력에 대해 실행마다 조금씩 다른 예측* 을 냈을 수 있다. 이게 점수를 얼마나 흔드는지는 가중치를 받아 돌려 봐야 알 수 있고, 나는 그러지 못했다(작업 환경에서 HuggingFace가 막혀 있다). 게다가 Code availability가 가리키는 건 GitHub가 아니라 Zenodo 스냅숏 \[11\]\(v2.0, 2024-10-23)이고, 나는 게재 당일의 GitHub 커밋을 기준으로 삼았다. 논문의 수치가 어느 쪽 코드로 만들어졌는지 논문은 밝히지 않는다.]

== 3. Results

#callout("✏️", kind: "define", [
  *정규화 점수* — 이 논문의 모든 막대그래프는 원점수가 아니라 정규화 점수다. 데이터셋마다 *비교한 모든 방법 중 최저를 0, 최고를 1* 로 놓고 선형으로 늘린 뒤 데이터셋끼리 평균 낸다. 데이터셋마다 난이도가 달라도 평균을 낼 수 있게 해 주지만, 3.3절에서 보듯 차이를 크게 보이게도 한다. *ROC AUC* 는 무작위로 고른 양성 하나가 음성 하나보다 높은 점수를 받을 확률이다(0.5가 무작위, 1이 완벽).
])

=== 3.1 무엇을 맞힐 수 있나? (장난감 함수)

먼저 1차원 장난감 함수들이다(#link("https://www.nature.com/articles/s41586-024-08328-6/figures/3")[Fig. 3]). 계단 함수처럼 매끄럽지 않은 함수에서 MLP는 무너지고 CatBoost는 계단으로만 근사하는데, TabPFN은 매끄러운 것과 거친 것을 둘 다 따라간다. 더 눈에 띄는 건 *분포* 를 내놓는다는 점이다. 이중 슬릿 실험의 광자 위치 *1,000개* 를 주면 봉우리가 여러 개인 간섭 무늬를 *1.2초* 에 그려 낸다. CatBoost는 분위수마다 모델을 따로 학습해야 하고, 기본값으로 *169.3초* 가 걸리면서 더 나쁜 분포를 냈다.

=== 3.2 기준선보다 얼마나 나은가?

#wide-fig-mn("fig-bench", "imgs/fig4_annot.jpg",
  "벤치마크 비교. a는 방법별 정규화 점수, b는 데이터셋별 CatBoost 대 TabPFN, c는 튜닝 시간에 따른 성능. 리뷰어 손글씨 주석",
  "기본값 TabPFN 하나가 4시간 튜닝한 트리들 위에 있다.",
  [Hollmann et al. (2025) Fig. 4, #link("https://doi.org/10.1038/s41586-024-08328-6")[Nature] (#link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0]). HTML 판 캡처, 손글씨 주석: 리뷰어.])

#lead[그래서 그림 4가 보여 주는 건,]

- 분류 정규화 ROC AUC에서 TabPFN 기본값 *0.939* 대 CatBoost 기본값 *0.752*\(차이 0.187). 둘 다 4시간 튜닝하면 *0.952* 대 *0.822*.
- 회귀 정규화 RMSE에서는 기본값끼리 *0.923* 대 *0.872*, 튜닝끼리 *0.968* 대 *0.875*. 분류만큼 벌어지진 않는다.
- 4c의 맨 왼쪽 별이 TabPFN 기본값, 평균 *2.8초* 다. 이게 오른쪽 점선(4시간 = 14,400초)에 있는 모든 기준선보다 높다. 14,400 ÷ 2.8 ≈ 5,140이 초록의 속도 배수다. 회귀는 *4.8초* 로 3,000배.
- 4b에서 점 하나가 데이터셋 하나다. 분류는 CatBoost가 이긴 데이터셋이 손에 꼽는다. 회귀 기본값끼리는 Wilcoxon $P = 0.0153$으로, 다른 세 비교($P < 0.001$)보다 확연히 빠듯하다.

Grinsztajn 벤치마크 \[4\]에서도 이겼다는 게 의미가 크다. 이 벤치마크는 "왜 트리가 아직 딥러닝보다 나은가"라는 논문이 만든 것이라, 트리가 특히 강하다고 알려진 데이터셋들이기 때문이다.

=== 3.3 정규화 점수는 무엇을 늘려 보여 주나?

그림 4a의 막대는 인상적이다. 그런데 같은 실험의 *원점수* 가 Extended Data Table 1에 같이 있다. 둘을 나란히 놓아 봤다.

#wide-fig-mn("fig-norm", "imgs/chart_norm.png",
  "Extended Data Table 1의 방법별 원래 ROC AUC 평균과 정규화 ROC AUC 평균을 나란히 그린 점 그래프",
  "같은 방법, 같은 데이터셋인데 정규화 축에서만 간격이 벌어진다.",
  [수치: Hollmann et al. (2025) Extended Data Table 1. 그림은 리뷰어가 그렸다.])

#lead[두 패널을 비교하면,]

- 원래 ROC AUC 평균은 TabPFN 기본값 *0.929*, AutoGluon(4시간) *0.926*, CatBoost(4시간) *0.920*, CatBoost 기본값 *0.913* 이다. 위 넷이 *0.016* 안에 다 들어온다.
- 정규화 축에서는 같은 넷이 *0.939, 0.914, 0.822, 0.752* 로 퍼진다. TabPFN과 CatBoost 기본값의 간격이 0.187 ÷ 0.016 ≈ 12배가 된다.
- 왜 이렇게 되나. 정규화는 데이터셋마다 *꼴찌와 1등 사이* 를 1로 늘린다. 표에는 로지스틱 회귀(원점수 평균 0.857), 기본값 SVM, MLP가 들어 있지만, 데이터셋 대부분에서 상위권은 원점수로 몇 백분의 일 안에 몰려 있다. 어떤 데이터셋에서 꼴찌와 1등의 차이가 0.05라면 상위권끼리의 0.01은 정규화 축에서 0.2가 된다. 쉬운 데이터셋일수록 배율이 커진다.

#crit[🤔 정규화 자체는 AutoML 벤치마크의 관행이라 잘못이 아니다. 데이터셋마다 난이도가 다른데 평균을 내야 하니까. 본문도 "정규화 ROC AUC로 0.187"이라고 정확히 적었다. 다만 "정규화"를 흘려 읽으면 누구나 ROC AUC 0.187로 받아들일 것이다. 원점수 표가 Extended Data에 있으니 숨긴 건 아니지만, 그림 4a 옆에 원점수를 한 줄이라도 적었으면 좋았겠다. 그리고 원점수로 봐도 *순서는 그대로다.* TabPFN 기본값이 4시간 튜닝한 어떤 트리보다 높다는 결론은 흔들리지 않는다. 바뀌는 건 결론이 아니라 *간격의 크기* 다.]

#lead[Extended Data Table 1에서 동료 모델들을 추려 보면,]

#wide[#table(
  columns: 5,
  [*방법*], [*정규화 ROC AUC*], [*원래 ROC AUC*], [*ROC AUC 1위 데이터셋 수*], [*평균 시간 (초)*],
  [TabPFN (PHE, 4시간)], [*0.971*], [*0.933*], [*15*], [13,754.9],
  [TabPFN (4시간 튜닝)], [0.952], [0.932], [6], [14,428.3],
  [*TabPFN 기본값*], [*0.939*], [*0.929*], [4], [*2.8*],
  [AutoGluon 1.0 (4시간)], [0.914], [0.926], [4], [9,660.1],
  [XGBoost (4시간)], [0.831], [0.920], [1], [14,444.3],
  [CatBoost (4시간)], [0.822], [0.920], [1], [14,437.1],
  [CatBoost 기본값], [0.752], [0.913], [0], [5.9],
  [LightGBM 기본값], [0.684], [0.908], [0], [0.6],
)]

시간 열에서 TabPFN 기본값(2.8초, GPU)이 CatBoost 기본값(5.9초, CPU)보다 *빠르다.* 다만 하드웨어가 다르다. LightGBM 기본값은 CPU로 0.6초다. 1위 수의 합이 34로 29를 넘는 건 동점을 모두 1위로 셌기 때문으로 보인다(표 설명에는 없다).

=== 3.4 자동 앙상블과 붙이면?

트리 하나가 아니라 여러 모델을 쌓고 튜닝하는 AutoGluon \[5\]은 다른 급의 상대다. 저자들은 TabPFN 쪽에도 같은 무기를 준다. TabPFN 설정 여러 개를 돌려 가중 평균하는 *TabPFN (PHE)* 다.

#wide-fig-mn("fig-ag", "imgs/fig5_annot.jpg",
  "데이터셋 변형과 하위 그룹별 견고성, 그리고 AutoGluon과의 승률 및 시간별 성능. 리뷰어 손글씨 주석",
  "분류에서는 기본값만으로 AutoGluon 4시간을 넘고, 회귀에서는 PHE가 있어야 넘는다.",
  [Hollmann et al. (2025) Fig. 5, #link("https://doi.org/10.1038/s41586-024-08328-6")[Nature] (#link("https://creativecommons.org/licenses/by/4.0/")[CC BY 4.0]). HTML 판 캡처, 손글씨 주석: 리뷰어.])

#lead[그래서 그림 5c, d가 보여 주는 건,]

- *분류:* 정규화 ROC AUC로 PHE *0.971*, TabPFN 기본값 *0.939*, AutoGluon 4시간 *0.914*. 기본값 하나가 4시간짜리 스택 앙상블보다 높다. 데이터셋 단위 승률도 PHE가 AutoGluon에 앞서고 Wilcoxon $P = 0.0024$.
- *회귀:* 그림에서 읽으면 TabPFN 기본값(약 5초)은 정규화 RMSE 약 *0.92* 로, AutoGluon의 첫 점(300초, 약 0.95)보다 *아래* 다. PHE가 300초 예산부터 AutoGluon 4시간을 넘고, 본문은 이를 *48배* 속도라고 적는다. 데이터셋 승률은 $P = 0.0101$.

#crit[🤔 그러니 초록의 "2.8초로 4시간 튜닝한 최강 기준선 앙상블을 이긴다"는 *분류* 에 대한 말이다. 초록도 "in a classification setting"을 붙이긴 했다. 회귀에서 AutoGluon을 넘는 건 기본값이 아니라 300초 이상 튜닝한 PHE다. 본문이 "회귀에서는 하이퍼파라미터 튜닝이 더 중요하다"고 적어 둔 그대로다.]

=== 3.5 무엇에 강하고 어디까지 믿을 수 있나?

그림 5a는 데이터셋을 일부러 망가뜨린 실험이다. 원래 열을 섞어 만든 *쓸모없는 특성* 을 90% 더 넣어도, 셀의 2%를 최대 1만 배로 뻥튀기한 *이상치* 를 넣어도, TabPFN은 MLP와 달리 거의 흔들리지 않는다. 그리고 학습 표본을 *절반만* 줘도 표본을 다 받은 CatBoost 기본값과 비슷하다. 2.2절에서 본 대로 생성기가 쓸모없는 열과 잡음을 섞어 넣었기 때문이라고 읽으면 앞뒤가 맞는다.

그림 5b는 결측값 유무, 범주형 유무, 행 수, 특성 수로 데이터셋을 나눠 본 것인데, 어느 쪽에서도 TabPFN의 상대 순위가 크게 변하지 않는다. 저자들은 바로 다음 문장에서 선을 긋는다. 이 결과가 *10,000행, 500특성 너머로 잘 확장된다는 증거로 읽혀서는 안 된다* 고.

#crit[🤔 그 선이 어디서 오는지는 2.3절의 막대그래프가 보여 준다. 사전학습 표는 행 2,048, 특성 160이 상한이었다. 그러니 평가 범위의 위쪽 끝은 이미 *학습 분포 밖* 이다. 5b의 "4,000–10,000행" 그룹에서 순위가 유지된다는 건 그래서 실제로 흥미로운 결과다. 90/10 분할이니 학습 행은 최대 9,000개, 행 방향으로 약 4.4배 외삽이 통한다는 뜻이기 때문이다. Extended Data Fig. 1에서는 *타깃에 이상치가 있는 데이터셋* 이 가장 눈에 띄는 차이를 보였다고 저자들이 직접 적는다(신뢰구간은 겹친다).]

=== 3.6 속도는 공짜인가?

학습은 빠르다. 하지만 *예측* 은 다르다.

- *fit + predict 한 번:* 분류 평균 *2.8초*, 회귀 *4.8초*\(RTX 2080 Ti). 이 시간이 앞의 모든 속도 비교의 기준이다.
- *학습 표 캐시:* 학습 행 10,000개, 특성 10개에서 CPU *32초 → 0.1초*\(약 *300배*), GPU *6배*. 특성 100개면 CPU *800배*, GPU *30배*. 이 측정은 전처리와 앙상블을 *뺀* 핵심 추론만이다.
- *샘플 하나 예측:* 같은 10,000행 × 10열 표에서 TabPFN *0.2초*\(GPU 없이 0.6초), CatBoost 기본값 *0.0002초*. 약 *1,000배* 느리다.
- *메모리:* 칸당 1,000바이트 미만으로 줄여 H100 한 장에서 *5,000만 칸*\(예: 500만 행 × 10특성)까지 예측할 수 있다고 적는다.

#crit[🤔 마지막 두 줄이 같이 놓여야 그림이 공정해진다. TabPFN은 "학습이 필요 없는" 모델이 아니라 *학습을 예측 시점으로 미룬* 모델이다. 계산량이 행 수의 제곱으로 늘고(본문의 $O(n^2 + m^2)$), 예측할 때마다 학습 표 전체를 문맥으로 끌고 다닌다. 그래서 한 번 학습해 수백만 번 예측하는 실시간 서비스에서는 1,000배 느린 쪽이 된다. 저자들도 Limitations 첫 항목에 이걸 적었다.]

=== 3.7 예측 말고 무엇을 할 수 있나?

저자들은 TabPFN이 "파운데이션 모델"인 근거로 네 가지를 보인다. 특성을 하나씩 조건부로 예측해 곱하는 방식의 *밀도 추정*(이상 탐지에 쓸 수 있다), 같은 방식으로 한 칸씩 뽑는 *합성 표본 생성*, 마지막 층의 $y$ 칸 표현을 꺼낸 *행 임베딩*, 그리고 사인 곡선 데이터셋으로 50번 돌린 *파인튜닝* 이다. 사인 곡선의 위상이 $pi$만큼 어긋나 라벨이 뒤집힌 경우에도 일반화했다는 결과가 흥미롭다.

#crit[🤔 다만 넷 다 *개념 증명* 이다. 밀도 추정과 생성은 German Credit 한 데이터셋, 임베딩은 손글씨 숫자(mfeat-factors) 한 데이터셋에서 그림으로 보여 줄 뿐, 다른 생성 모델이나 이상 탐지기와의 정량 비교가 없다. 밀도는 특성 순서에 따라 달라져서 순서 24개를 평균 낸다는데, 그 분산이 얼마인지도 없다.]

== 4. Conclusion

표 데이터에서 처음으로 "한 번 학습한 신경망 하나"가 데이터셋마다 튜닝한 트리들을 넘었다. 그것도 GPU 여덟 장, 2주라는 학계가 감당할 만한 비용으로. 학습 알고리즘 자체를 합성 데이터로부터 학습한다는 발상이 장난감 문제를 넘어 실전에서 통한 첫 사례라는 점에서 놀랍다.

다만 내가 읽으며 남은 질문은 이렇다.

- *무엇을 배운 것인가?* 성능의 상한은 사전분포가 정하는데, 그 사전분포의 코드가 없다. 그래서 "실제 데이터를 안 써서 테스트셋 오염이 없다"는 장점도 반만 검증된다. 생성기의 하이퍼파라미터를 *개발용 실제 데이터셋* 에서 골랐다고 하니, 실제 데이터의 정보는 그 경로로 들어왔다. 개발 셋과 평가 셋이 겹치지 않는다고 적었지만, 같은 OpenML 생태계의 표들이다.
- *회귀에서는 왜 덜 강한가?* 기본값끼리 $P = 0.0153$, AutoGluon에는 기본값으로 못 미친다. 막대 분포의 칸 경계를 사전분포의 분위수로 고정한 설계가 실제 타깃 분포와 어긋날 때 무슨 일이 생기는지 궁금하다. 저자들도 "매우 매끄럽지 않은 회귀"에서는 CatBoost, XGBoost, AutoGluon이 더 나을 것이라고 적는다.
- *재현은 어디까지 가능한가?* 공개된 것은 추론 코드와 가중치뿐이고, 그 추론 코드는 게재 시점에 실행마다 다른 지문 특성을 만들었다. 논문의 숫자가 어느 코드로 나왔는지는 모른다. 가중치를 받아 `PYTHONHASHSEED`만 바꿔 돌려 보면 점수가 얼마나 흔들리는지 바로 잴 수 있을 것이다.
- *10,000행 너머는?* 이 논문은 스스로 선을 그었고, 그 뒤 Prior Labs는 TabPFN-2.5 \[8\]와 TabPFN-3 계열로 선을 계속 밀었다. 그 과정에서 가중치 라이선스가 비상업용으로 바뀐 것까지 포함해 *별도 글* 로 다뤄 보려 한다.

읽어 주셔서 감사하다. 틀린 부분이나 다르게 읽히는 부분이 있으면 알려 주시면 좋겠다.

#callout("✏️", kind: "define", [
  *재현 방법* — 지문 특성의 두 문제(프로세스마다 바뀌는 값, 테스트 쪽 이중 소금)는 `2e6c002a`의 `model/preprocessing.py` L476–523 로직을 그대로 옮긴 스크립트로 확인했다. 가중치는 필요 없다.
  ```python
  # fp_demo.py — 2e6c002a의 AddFingerprintFeaturesStep 로직
  import numpy as np
  def h(a): return hash(a.tobytes()) % 10**12 / 10**12
  X, salt = np.array([[1., 2.], [1., 2.], [3., 4.]]), 12345
  seen, tr = set(), []
  for r in X + salt:
      k, v = 0, h(r)
      while v in seen: k += 1; v = h(r + k)
      seen.add(v); tr.append(round(v, 3))
  print(tr, round(h(np.array([1., 2.]) + salt + salt), 3))  # 테스트 행 (1, 2)
  ```
  `PYTHONHASHSEED=1`이면 `[0.589, 0.72, 0.655] 0.232`, `=2`면 `[0.612, 0.673, 0.081] 0.063`이 나온다. 환경 변수 없이 실행하면 매번 다르다.
])

== References

+ #link("https://doi.org/10.1038/s41586-024-08328-6")[Accurate predictions on small data with a tabular foundation model] — Hollmann 외, Nature 637, 319–326 (2025)
+ #link("https://arxiv.org/abs/2207.01848")[TabPFN: A Transformer That Solves Small Tabular Classification Problems in a Second] — Hollmann 외, ICLR 2023
+ #link("https://arxiv.org/abs/2112.10510")[Transformers Can Do Bayesian Inference] — Müller 외, ICLR 2022
+ #link("https://arxiv.org/abs/2207.08815")[Why do tree-based models still outperform deep learning on typical tabular data?] — Grinsztajn 외, NeurIPS 2022
+ #link("https://arxiv.org/abs/2003.06505")[AutoGluon-Tabular: Robust and Accurate AutoML for Structured Data] — Erickson 외, arXiv:2003.06505 (2020)
+ #link("https://arxiv.org/abs/1911.02150")[Fast Transformer Decoding: One Write-Head is All You Need] — Shazeer, arXiv:1911.02150 (2019)
+ #link("https://github.com/PriorLabs/TabPFN")[PriorLabs/TabPFN] — 공식 저장소. 대조 기준 커밋 `2e6c002a` (Prior Labs License 1.0)
+ #link("https://arxiv.org/abs/2511.08667")[TabPFN-2.5: Advancing the State of the Art in Tabular Foundation Models] — Grinsztajn 외 (Prior Labs), arXiv:2511.08667 (2025)
+ #link("https://www.nature.com/articles/d41586-024-03852-x")[The AI tool that can interpret any spreadsheet instantly] — McElfresh, Nature News & Views (2025-01-08)
+ #link("https://arxiv.org/abs/2205.12934")[Amortized Inference for Causal Structure Learning] — Lorch 외, NeurIPS 2022
+ #link("https://doi.org/10.5281/zenodo.13981285")[TabPFN v2.0 코드·모델 아카이브] — Zenodo (2024-10-23). 논문의 Code availability가 가리키는 판

#html.elem("p", attrs: (class: "rv-credit"))[*Built with TabPFN.* 이 글의 코드 발췌는 #link("https://github.com/PriorLabs/TabPFN")[PriorLabs/TabPFN]에서 가져왔고, Prior Labs License 1.0 제10조에 따라 이 문구를 표시하며 라이선스 사본을 #link("code/LICENSE.txt")[함께 둔다]. 형식은 Ramith Hettiarachchi의 #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[ESM-2 리뷰]를 본떴다.]

#review-scripts()
