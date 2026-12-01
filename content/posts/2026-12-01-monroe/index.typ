#import "/config.typ": template, tufted, base
#import "/lib/review.typ": *
#show: template.with(title: "Monroe (A Molecular Foundation Model for In-Context Probabilistic Inference)")

#let src = "code/"
#let C1 = rgb("#cf3f37")
#let C2 = rgb("#8b5a8f")
#let C3 = rgb("#b9760c")
#let C4 = rgb("#2d6bb3")

= Monroe (A Molecular Foundation Model for In-Context Probabilistic Inference)

_Monroe: A Molecular Foundation Model for In-Context Probabilistic Inference_

2026-12-01 작성. Błażej Banaszewski (Graphcore · Max Planck Institute of Biochemistry), Andrew W. Fitzgibbon (Graphcore). #link("https://arxiv.org/abs/2608.18982")[arXiv:2608.18982], NeurIPS 2026 채택, CC BY 4.0.

#callout("✏️", [
  _이 글은 내가 논문을 제대로 이해하려고 쓴 요약이라 틀린 곳이 있을 수 있다. 피드백은 언제든 환영한다._ 본문과 수치는 arXiv HTML 전문 *v3*\(2026-11-13)에서 2026-12-01에 읽었다. 그림 1과 그림 3은 저자가 공개 저장소에 올려 둔 원본 PNG이고, 논문이 CC BY 4.0이라 그 위에 직접 주석을 달았다. 코드 대조 기준은 #link("https://github.com/blazejba/Monroe")[blazejba/Monroe] \[2\]의 `48fc84f`\(2026-11-23, MIT)다. 승률 재계산에는 저장소가 함께 공개한 결과 JSON만 썼고, 통계는 저장소 코드를 가져다 쓰지 않고 `scipy`로 따로 구현해 맞춰 봤다.
])

== 💡 Highlights

#callout("💡", kind: "highlight", [
  - *58.5M* 파라미터 그래프 트랜스포머를 분자 *약 8,100만 개* 에 *1,152개* 태스크로 한 번에 사전학습한다. H100 *4장, 26시간* 이다.
  - 다운스트림에서는 인코더를 *얼린 채* 720차원 임베딩만 뽑아 TabPFN에 넘긴다. 파인튜닝도 하이퍼파라미터 탐색도 없다.
  - Polaris *28개* 태스크 *전부* 에서 최고이거나 최고와 구별되지 않는다(승률 *100%*). MoleculeACE는 *86.7%*, RMSE *0.629*\(2위 0.641).
  - 그 승률은 *등분산* Tukey HSD 기준이다. 정작 부록 D는 방법마다 분산이 생기는 경로가 다르고 그래서 표준편차가 갈리는 것이 옳게 드러난 것이라고 설명한다. 같은 결과 JSON을 *불등분산* Games-Howell로 다시 돌리면 Polaris는 *89.3%*, MoleculeACE는 *83.3%* 가 된다. 1위는 두 기준 모두 Monroe지만, 2위 MiniMol#sub[PFN]은 *75% → 35.7%* 로 주저앉는다.
  - 부록 B의 구조 목록(`node_proj` 입력 *156*, 입력 투영 *272.2K*)은 공개 코드·공개 체크포인트와 맞지 않는다. 코드대로면 각각 *400* 과 *416.3K* 다. 그리고 초록이 내세운 TabPFN *v3* 가중치는 등록과 토큰이 필요한 *라이선스 게이트* 뒤에 있다.
])

== 1. Introduction

=== 1.1 신약 데이터는 작고, 작으면 파인튜닝이 진다

분자 물성 예측에서 쓸 수 있는 라벨은 보통 수십에서 수백 개다. 실험 하나에 사람과 시약과 시간이 들어가기 때문이다. 그런데 지난 몇 년의 표준 처방은 "큰 모델을 사전학습한 뒤 태스크마다 파인튜닝"이었다. 라벨 50개짜리 태스크에 5,000만 파라미터를 얹고 그래디언트를 흘리는 셈이다.

실제로 잘 되지도 않는다. 이 논문이 인용하는 Praski 외 \[9\]의 결론은 냉정하다. 사전학습 임베딩 모델 대부분이 그냥 ECFP 지문을 못 이긴다.#footnote[이 논문의 기준선 중 하나인 GBM이 정확히 그 대조군이다. 사전학습 없이 count 기반 ECFP4 + RDKit 2D 서술자를 LightGBM에 넣고 태스크마다 랜덤 서치로 튜닝한다.]

그렇다면 질문은 이렇게 된다. *라벨 50개짜리 태스크에 파인튜닝 말고 다른 적응 방법은 없을까?*

=== 1.2 배경: 파인튜닝 대신 문맥에 넣기

PFN(prior-data fitted network)은 데이터셋 전체를 입력 하나로 받는다. 학습 행과 테스트 행을 한꺼번에 넣으면 forward 한 번으로 답이 나오고, 가중치는 바뀌지 않는다. 표 데이터에서 이걸 해내는 모델이 TabPFN \[3\]이다.#footnote[TabPFN v2는 #link(base + "/posts/2026-12-01-tabpfn/")[따로 리뷰했다]. 합성 표 약 1억 3천만 개로 사전학습한 트랜스포머가, 4시간 튜닝한 그래디언트 부스팅을 2.8초 만에 앞선다.]

#callout("✏️", kind: "define", [
  *in-context 예측* — 파라미터를 갱신하는 대신, 학습 예시를 입력의 일부로 넣어 예측을 얻는 방식. PFN은 사전분포에서 뽑은 가짜 데이터셋으로 미리 학습해 두어, 이 forward 한 번이 그 사전분포 아래의 베이즈 사후예측분포를 근사하게 만든다 \[3\].
])

Monroe \[1\]의 발상은 단순하다. *분자를 표의 한 행으로 바꿔 주는 인코더를 만들고, 그다음은 TabPFN에 맡긴다.* 인코더가 분자 → 720차원 벡터를 담당하고, 라벨 50개에 맞춰 예측기를 만드는 일은 TabPFN이 문맥 안에서 한다. 파인튜닝할 파라미터가 아예 없다.

=== 1.3 이 논문이 하는 일

- *사전학습*
  - 데이터: PM6 \[10\] 반경험 양자화학 라벨, 분자 *약 8,100만 개* 에 분자당 *62개* graph-level 물성#footnote[PM6와 PCBA 모두 라벨은 Beaini 외 \[11\]가 정리한 판을 쓴다.]
    - \+ PCBA 바이오어세이 *1.56M* 분자. 어세이 *1,328개* 중 필터를 통과한 *1,089개*
    - \+ conformer denoising 태스크 *1개* → 합쳐서 *T = 1,152개* 태스크
  - 모델: GRIT \[12\] 기반 그래프 트랜스포머, *720차원 · 10층 · 10헤드 · 58.5M*
  - 하드웨어: H100 *4장* 에 *26시간*
- *기여*
  - 태스크 1,152개를 *Uncertainty Weighting* 하나로 묶는다(그래디언트 기반 방법은 T번 backward가 필요해서 불가능하다)
  - 입체화학을 *보조 에지* 로 넣는다. 좌표만으로는 거울상 이성질체가 같은 입력으로 붕괴한다
  - 다운스트림은 *동결 인코더 + TabPFN*
- *결과*: Polaris 승률 *100%*\(평균 순위 3.71), MoleculeACE 승률 *86.7%*, RMSE *0.629*

== 2. Method

=== 2.1 인코더는 분자에서 무엇을 읽는가?

#wide-fig("fig-pipe", "imgs/fig1_annot.jpg",
  "Monroe 전체 파이프라인: 그래프 구성, 그래프 트랜스포머, 멀티태스크 손실, 그리고 동결 인코더 + TabPFN",
  "사전학습은 왼쪽에서 오른쪽으로 한 번, 다운스트림은 오른쪽 패널 C 하나로 끝난다",
  [원본 Figure 1, Banaszewski & Fitzgibbon (2026), #link("https://arxiv.org/abs/2608.18982")[arXiv:2608.18982] (CC BY 4.0). 번호와 손글씨는 리뷰어.])

#mk(1) 입력은 분자 그래프다. 원자와 결합의 범주형 특성은 임베딩해서 더하고, 전기음성도·1차 이온화 에너지·공유결합 반지름 같은 연속 스칼라 *8개* 는 RBF로 펼치고, 그래프 구조는 random-walk 위치 인코딩으로 넣는다. 결합 길이도 RBF로 들어간다. 좌표는 RDKit이 만든 conformer에서 온다.

#mnote[✏️ *RBF(radial basis function) 확장* — 스칼라 하나를 여러 개의 종 모양 함수에 통과시켜 벡터로 바꾸는 것. 값의 크기를 그대로 주는 대신 "어느 구간에 있는지"를 분산해 표현해서, 신경망이 비선형 관계를 잡기 쉬워진다.]

여기서 #hl(1)[입체화학]이 문제가 된다. 인코더가 먹는 특성은 회전과 반사에 불변이라, 거울상 이성질체(R/S)와 E/Z 이성질체가 *같은 입력으로 붕괴한다.* 논문이 인용한 Nikitin 외 \[8\]의 수치가 인상적이다. SE(3)-등변 베이스라인이 보조 에지 없이는 R/S를 *38%* 만 구별하고, 에지를 넣으면 *96%* 가 된다. Monroe도 그 논문의 LoQI를 따라 보조 에지를 넣는다. E/Z는 같은 쪽·반대쪽 에지를, R/S는 CIP 우선순위 이웃을 잇는 radial·cyclic 에지를 쓴다.

#mk(2) 이것들이 GRIT 트랜스포머 10층을 지나고, multi-head attention pooling이 분자 하나를 *720차원 벡터 z* 하나로 접는다.

=== 2.2 태스크 1,152개를 어떻게 한 손실로 묶는가?

#mk(3) 태스크마다 경량 MLP 헤드가 붙고, 손실 종류도 타깃에 맞춰 다섯 가지다(Huber, log-Huber, Beta NLL, ordinal CE, focal BCE). 문제는 이 1,152개를 어떤 비율로 더하느냐다. 그래디언트 기반 멀티태스크 방법들은 태스크마다 backward를 한 번씩 해야 해서, T가 1,000을 넘으면 아예 쓸 수 없다.

그래서 *Uncertainty Weighting* \[6\]이다. 태스크마다 학습 가능한 $sigma_t$를 두고 $sum_t cal(L)_t \/ (2 sigma_t^2) + log sigma_t$를 최소화한다. 노이즈가 큰 태스크는 $sigma_t$가 커지면서 자동으로 비중이 내려간다. backward는 여전히 한 번이다.

여기에 정규화 두 개가 붙는다. 하나는 *conformer denoising*\(그림 1의 $cal(L)^n_"conf"$)이다. PM6가 최적화한 좋은 좌표와 RDKit이 뽑은 나쁜 좌표를 섞어 입력으로 주고, 좋은 좌표를 복원하게 한다. 다른 하나는 *embedding decorrelation*\(VICReg \[7\] 정신)으로, 배치 안 fingerprint 공분산의 비대각 항을 0으로 민다.

섞는 비율은 본문이 끝까지 적어 둔다. $eta = 1$이 확률 0.1, $eta = 0$이 확률 0.8, $eta tilde.op cal(U)(0.4, 0.6)$이 확률 0.1이다. 코드와 맞춰 보면 그대로다.

#wide(panel("monroe/train/dataset.py", "@48fc84f", code-panel(read(src + "dataset.py"),
  ((510, 525),),
  marks: ((520, 525, 3),),
  badges: ("520": 3),
)))

세 갈래가 글자까지 같다(`r < 0.1` → 1.0, `r < 0.9` → 0.0, 나머지는 `uniform(0.4, 0.6)`). 여기는 본문과 코드가 어긋날 데가 없다. 대신 코드를 읽어야 보이는 것이 둘 있다. `q = 1.0`이면 입력 좌표가 곧 정답 좌표이므로, 10%의 경우 이 태스크는 *항등 함수* 를 배우는 셈이다. 그리고 PM6 좌표가 없는 PCBA 분자는 `q = 0.0`으로 강제돼서 denoising에 아예 기여하지 않는다(L513–515).

=== 2.3 다운스트림: 파인튜닝할 파라미터가 없다

#mk(4) 사전학습이 끝나면 MLP 헤드를 전부 버리고 인코더만 남긴다. 다운스트림 태스크가 오면 학습 분자와 테스트 분자를 모두 인코더에 통과시켜 720차원 임베딩을 뽑고, `(z_train, y_train, z_test)`를 TabPFN에 넘긴다. 끝이다. 논문의 표현대로 "테스트 시점의 명시적 베이즈 추론이 아니라 분할상환된 in-context 예측"이다.

#crit[🤔 Table 4를 보면 이 선택이 꽤 결정적이다. 같은 인코더에 MLP 헤드를 붙이면 MoleculeACE RMSE가 0.637 → 0.723으로 무너지고, LoRA 어댑터를 얹어 파인튜닝해도 0.653으로 순수 in-context보다 나쁘다. 적은 라벨에서 그래디언트를 흘리는 것 자체가 손해라는 뜻이다.]

=== 2.4 🤔 부록 B의 구조 목록은 공개된 모델이 아니다

부록 B는 `print(model)` 결과를 그대로 싣는다. 친절한 부록인데, 숫자가 공개 코드와 맞지 않는다.

#wide(panel("monroe/model/grit.py", "@48fc84f", code-panel(read(src + "grit.py"),
  ((330, 341),),
  marks: ((332, 332, 1), (333, 336, 2), (341, 341, 3)),
  badges: ("332": 1, "334": 2, "341": 3),
)))

#html.elem("table", attrs: (class: "rv-table"))[
  #table(columns: 4,
    [], [부록 B], [공개 코드·체크포인트], [],
    [`node_proj` 입력], [156], [400], [#mk(1)],
    [`edge_proj` 입력], [180], [176], [#mk(2)],
    [RWPE 처리], [`Linear(20, 720)` 2개], [`Linear(16, 10)` 1개], [#mk(3)],
    [입력 투영 파라미터], [272.2K], [416.3K], [],
  )
]

#mk(1) 코드의 `node_in_dim`은 `emb_dim + node_float_dim * rbf_dim + walk_len`이다. 스칼라 8개를 RBF 32칸으로 펼치니 $128 + 8 times 32 + 16 = 400$이다. 부록의 156은 $128 + 8 + 20$, 즉 스칼라를 *펼치지 않고 그대로* 넣고 random walk 길이가 *20* 일 때의 값이다. #mk(2) 에지 쪽은 $128 + 32 + "walk_len"$이라 180이 되려면 역시 walk_len이 20이어야 하는데, 공개 기본값도 공개 체크포인트의 `config.json`도 *16* 이다. #mk(3) RWPE를 받는 모듈 자체도 다르다. 부록은 720차원으로 올리는 투영 두 개인데, 코드에는 어텐션 바이어스를 만드는 `Linear(walk_len, num_heads)` 하나뿐이다.

검산해 보면 어긋남이 우연이 아니다. 부록의 전제(156, 180, RWPE 20차원 투영 2개)로 파라미터를 세면 *272,160* 으로, 부록이 적은 "Input projections: 272.2K"와 소수점까지 맞는다. 공개 코드 전제로 세면 416.3K다. 즉 부록 B는 *일관된 어떤 모델* 의 출력이되, 그 모델이 지금 공개된 모델이 아니다.

흥미로운 건 논문 안에서도 편이 갈린다는 점이다. 3.1절의 식 (1)은 투영 행렬을 $W_I in RR^(d_h times (d_"emb" + F_"node" + R))$로 적는다. 스칼라를 *펼치지 않고* 그대로 잇는다는 뜻이라 부록 B와 같은 편이다. 반대로 그림 1B는 node features를 "chemical scalar features *(RBF)*"라고 그려 놓았다. 그림과 코드가 한편, 식 (1)과 부록 B가 다른 한편이다.

#crit[🤔 저장소의 커밋 이력이 어느 쪽이 현재인지 알려 준다. 이 코드는 전부 v1 공개 당일(`3e138d9`, 2026-08-19)에 한 번에 올라왔고, 그 뒤로 `grit.py`는 손대지 않았다. 공개 체크포인트 두 개의 `config.json`도 모두 `walk_len: 16`이다. 즉 식 (1)과 부록 B가 더 앞선 판을 기록하고 있고, v3까지 그대로 실려 왔다. 재현하려는 사람에게는 체크포인트의 `config.json`이 가장 믿을 만한 기록이다. 모델 크기가 크게 달라지는 건 아니지만(58.50M 대 약 58.64M), 부록을 보고 구조를 다시 세우면 다른 모델이 나온다.]

== 3. Results

=== 3.1 얼마나 잘 맞히나?

벤치마크는 둘이다. Polaris 28개 태스크(ADMET·생물활성 등 실제 신약 데이터)와 MoleculeACE 30개 태스크다. 후자는 *activity cliff* 를 일부러 모은 어려운 쪽이다 \[5\]. 구조가 거의 같은데 활성이 크게 다른 쌍이라, 지문 유사도에 기대는 모델이 무너지는 지점이다.

#html.elem("table", attrs: (class: "rv-table"))[
  #table(columns: 5,
    [방법], [Polaris 승률], [Polaris 평균순위], [MACE RMSE], [Cliff RMSE],
    [MolFormer], [10.7], [17.57], [0.748±0.018], [0.854±0.027],
    [CheMeleon], [46.4], [13.25], [0.662±0.016], [0.760±0.026],
    [MiniMol], [42.9], [11.39], [0.703±0.018], [0.794±0.031],
    [CheMeleon#sub[PFN]], [42.9], [11.46], [0.641±0.013], [0.741±0.020],
    [GBM], [46.4], [10.04], [0.680±0.020], [0.769±0.023],
    [MiniMol#sub[PFN]], [75.0], [5.82], [0.642±0.004], [0.760±0.008],
    [*Monroe*], [*100.0*], [*3.71*], [*0.629±0.004*], [*0.737±0.006*],
  )
]

*그래서 이 표가 말하는 건,*

- Monroe가 Polaris 28개 태스크 *전부* 에서 최고이거나 최고와 통계적으로 구별되지 않는다. 평균 순위도 3.71로 가장 낮다.
- 어려운 MoleculeACE에서 격차가 벌어진다. RMSE *0.629* 대 2위 *0.641*, cliff RMSE는 *0.737* 대 *0.741* 이다.
- 눈에 띄는 건 *GBM* 이다. 사전학습을 전혀 하지 않은 ECFP4 + LightGBM이 Polaris 평균 순위 *10.04* 로 CheMeleon(13.25), MiniMol(11.39), CheMeleon#sub[PFN]\(11.46)을 모두 앞선다. 1.1절의 "사전학습 임베딩이 지문을 못 이긴다"가 이 논문의 표 안에서도 절반쯤 재연된다.
- TabPFN을 붙이는 것만으로도 크게 오른다. MiniMol은 승률 42.9 → 75.0, CheMeleon은 MoleculeACE RMSE 0.662 → 0.641이다.

마지막 항목은 이 논문이 따로 강조하는 부분이라 Table 2가 더 자세히 쪼갠다. 기존 모델마다 *동결 임베딩 + PFN*\(PFN#sub[PT]), *파인튜닝 후 PFN*\(PFN#sub[FT]), *원래 방식*\(native)의 Polaris 승률을 비교한 것이다.

#html.elem("table", attrs: (class: "rv-table"))[
  #table(columns: 4,
    [모델], [PFN#sub[PT]], [PFN#sub[FT]], [native],
    [MiniMol], [*92.9*], [85.7], [57.1],
    [CheMeleon], [75.0], [*96.4*], [92.9],
    [MolFormer], [39.3], [71.4], [*92.9*],
  )
]

모델마다 최적이 다르다는 게 재미있다. MiniMol은 동결한 채 PFN을 얹는 쪽이, CheMeleon은 파인튜닝까지 한 뒤 얹는 쪽이 낫다(그래서 이름이 각각 MiniMol#sub[PFN], CheMeleon#sub[PFN]이다). 반면 *MolFormer는 원래 방식이 제일 낫다.* 서열만 보는 모델의 임베딩은 PFN이 쓰기 좋은 모양이 아니라는 뜻으로 읽힌다. "PFN을 붙이면 좋아진다"가 무조건은 아닌 셈이다.

=== 3.2 🤔 "100%"는 어떤 검정 기준의 100%인가?

이 논문의 평가 프로토콜은 Ash 외 \[4\]와 CheMeleon 쪽 Burns 외를 따른다. "승자"는 *최고 성능과 통계적으로 구별되지 않는* 방법이다. 그러니 승률은 검정 방법에 직접 달려 있다. 저장소가 결과 JSON(방법 7개 × 시드 5개 × 태스크 전부)을 함께 공개했으니 직접 확인할 수 있다.

#gallery(
  links: "a-def>a-fig,a-def>a-tab",
  cell(
    "fig-stats",
    panel("monroe/analysis/stats.py", "@48fc84f", code-panel(read(src + "stats.py"),
      ((1, 7), (101, 107), (123, 124)),
      marks: ((5, 5, 1), (106, 106, 1), (123, 124, 1)),
      badges: ("5": 1, "106": 1, "123": 1),
      anchors: ("106": "a-def"),
    )),
    "모듈의 기본값은 불등분산, 즉 Games-Howell이다",
    [#link("https://github.com/blazejba/Monroe/blob/48fc84f/monroe/analysis/stats.py")[blazejba/Monroe] (MIT). 발췌·주석: 리뷰어.],
  ),
  cell(
    "fig-gen-fig",
    panel("scripts/analysis/generate_figures.py", "@48fc84f", code-panel(read(src + "generate_figures.py"),
      ((187, 196),),
      marks: ((195, 195, 2),),
      badges: ("195": 2),
      anchors: ("195": "a-fig"),
    )),
    "그림 3을 그리는 자리에서 등분산으로 덮어쓴다",
    [#link("https://github.com/blazejba/Monroe/blob/48fc84f/scripts/analysis/generate_figures.py")[blazejba/Monroe] (MIT). 발췌·주석: 리뷰어.],
  ),
  cell(
    "fig-gen-tab",
    panel("scripts/analysis/generate_tables.py", "@48fc84f", code-panel(read(src + "generate_tables.py"),
      ((418, 425),),
      marks: ((424, 424, 2),),
      badges: ("424": 2),
      anchors: ("424": "a-tab"),
    )),
    "표를 만드는 자리에서도 똑같이 세 번",
    [#link("https://github.com/blazejba/Monroe/blob/48fc84f/scripts/analysis/generate_tables.py")[blazejba/Monroe] (MIT). 발췌·주석: 리뷰어.],
  ),
)

#mk(1) 통계 모듈의 함수 이름은 `games_howell_test`이고, 모듈 독스트링은 그것을 "불등분산 Tukey HSD"라고 설명하며, 기본값은 `equal_var: bool = False`다. #mk(2) 그런데 실제로 논문의 표와 그림을 만드는 두 스크립트는 네 자리 전부에서 `equal_var=True`로 덮어쓴다. 주석도 솔직하다. "Tukey HSD, as the paper reports."

여기서 분명히 해 둘 것이 있다. *논문은 이 가정을 숨기지 않는다.* 4절이 Tukey HSD를 쓴다고 적고, 부록 A는 태스크별 신뢰구간 그림을 설명하면서 "등분산 가정에서 나온 합동 분산"을 쓰기 때문에 한 패널 안의 오차 막대 길이가 모두 같다고 명시한다.

문제는 *그 가정이 맞느냐* 인데, 반대 방향의 논증 역시 논문 안에 있다. 부록 D는 방법마다 분산의 출처가 *구조적으로 다르다* 고 설명한다. Monroe나 MiniMol#sub[PFN]처럼 고정된 사전학습 임베딩을 쓰는 방법은 TabPFN 내부 샘플링에서만 분산이 생기고, 파인튜닝하는 쪽은 최적화·데이터 분할·초기화가 모두 섞인다. 그래서 전자의 표준편차가 유의하게 낮게 나오는 것이 "올바르게 드러난 것"이라고 쓴다. Table 1의 오차 막대가 그대로 보여 준다. Monroe는 ±0.004, CheMeleon은 ±0.016으로 네 배다.

공정하게 덧붙이면, 같은 문단이 *"이 여러 분산 출처는 본문의 쌍비교 프로토콜이 감안한다"* 고 끝맺는다. 저자 쪽 입장은 "검정이 알아서 처리한다"인 셈이다. 그런데 그 프로토콜의 실제 설정이 등분산이라는 게 내가 걸리는 지점이다.

그래서 같은 JSON을 두 기준으로 다시 돌려 봤다.

#wide-fig-mn("fig-gh", "imgs/chart_gh.png",
  "Tukey HSD와 Games-Howell에서의 승률 비교. 두 기준 모두 BH-FDR α=0.05",
  "Monroe는 거의 움직이지 않고, 2위 경쟁자가 가장 크게 흔들린다",
  [리뷰어가 Monroe 저장소의 결과 JSON에서 직접 계산했다. Tukey 열은 논문 Table 1·Figure 3과 소수점까지 일치한다.])

*이 그림에서 읽을 것은,*

- 먼저 *왼쪽 점들이 논문과 완전히 일치한다.* `scipy.stats.tukey_hsd`와 BH-FDR을 따로 구현해 돌린 값이 Table 1의 승률 7개, Figure 3의 막대 14개, MoleculeACE RMSE·cliff 값까지 그대로 나왔다. 논문의 보고도, 내 재계산 파이프라인도 서로를 검증한 셈이다.
- Games-Howell로 바꾸면 Monroe는 *100.0 → 89.3*, *86.7 → 83.3* 으로 내려간다. "28개 전부"라는 문장은 더 이상 성립하지 않지만, *두 기준 모두에서 1위는 여전히 Monroe다.*
- 정작 크게 흔들리는 쪽은 경쟁자다. MiniMol#sub[PFN]은 Polaris에서 *75.0 → 35.7*, MoleculeACE에서 *70.0 → 40.0* 으로 반 토막 난다. 반대로 GBM은 MoleculeACE에서 *16.7 → 46.7* 로 거의 세 배가 된다. 분산이 큰 방법일수록 불등분산 검정에서 "구별되지 않음"이 늘어나기 때문이다.
- FDR 보정 구현 탓은 아니다. Tukey/Games-Howell × BH 보정/무보정의 네 조합을 전부 돌려 봤고, 움직이는 축은 언제나 분산 가정 쪽이었다.

#wide-fig("fig-win", "imgs/fig3_annot.jpg",
  "논문 Figure 3: 두 벤치마크의 승률과 쌍별 비교 행렬",
  "가운데 행렬은 행이 열보다 유의하게 나쁘지 않은 태스크 수다",
  [원본 Figure 3, Banaszewski & Fitzgibbon (2026), #link("https://arxiv.org/abs/2608.18982")[arXiv:2608.18982] (CC BY 4.0). 빨간 표시와 손글씨는 리뷰어.])

가운데 행렬을 읽을 때 한 가지 주의할 게 더 있다. 그림 캡션은 이 숫자를 "y축 모델이 x축 모델을 *이긴* 태스크 수"라고 적는데, 그림을 그리는 코드는 `matrix[i, j] = wins + ties`로 *비긴 것까지 더한다*\(`monroe/analysis/plots.py` L188–190). Monroe 행이 Polaris에서 전부 28인 것도 그래서다. 28개를 다 이겼다는 뜻이 아니라 한 번도 유의하게 뒤지지 않았다는 뜻이다. 본문의 승률 정의와는 일관되니 캡션 쪽 표현이 느슨한 경우로 보인다.

#crit[🤔 오해를 피하려고 다시 적는다. 이건 결과가 틀렸다는 얘기가 아니다. Tukey HSD는 흔한 선택이고, 저자는 검정 방법을 본문과 부록에 명시했으며, 코드와 결과를 공개했기에 내가 이렇게 확인할 수 있었다. 다만 *부록 D의 논증과 실제 검정 설정이 서로 반대 방향* 이고, 하필 그 선택이 초록·그림·결론에 모두 등장하는 "100%"라는 숫자를 만든다. 두 기준을 나란히 싣고 "어느 쪽이든 1위"라고 쓰는 편이 오히려 더 강한 주장이었을 것 같다.]

=== 3.3 무엇이 실제로 기여했나?

여기서 한 가지 주의할 게 있다. Table 3의 쌍비교는 *그룹 안에서만* 수행된다. 그래서 채택 모델(맨 윗줄)의 Polaris 승률이 그룹마다 다르게 적힌다. 비교는 반드시 같은 그룹 안에서 해야 한다.

#html.elem("table", attrs: (class: "rv-table"))[
  #table(columns: 5,
    [그룹], [변형], [Polaris 승률], [MACE RMSE], [Cliff RMSE],
    [멀티태스크], [*UW*\(채택)], [75.0], [0.629±0.003], [0.737±0.005],
    [], [EW], [67.9], [0.633±0.003], [0.743±0.006],
    [], [RLW], [42.9], [0.634±0.004], [0.746±0.006],
    [], [STCH], [39.3], [*0.627±0.003*], [0.738±0.006],
    [], [DWA], [7.1], [0.680±0.003], [0.788±0.005],
    [denoising], [*있음*\(채택)], [92.9], [0.629±0.003], [0.737±0.005],
    [], [없음], [60.7], [0.638±0.003], [0.749±0.005],
    [stereo 에지], [*있음*\(채택)], [78.6], [0.629±0.003], [0.737±0.005],
    [], [없음], [53.6], [0.633±0.004], [0.741±0.007],
    [decorrelation], [*$w=8$*\(채택)], [92.9], [0.629±0.003], [0.737±0.005],
    [], [$w=0$], [67.9], [*0.626±0.004*], [0.739±0.005],
    [데이터], [*전부*\(채택)], [89.3], [0.629±0.003], [0.737±0.005],
    [], [PCBA 제거], [32.1], [0.641±0.004], [0.750±0.005],
    [], [S#sub[0]만 (들뜬 상태 제거)], [28.6], [0.651±0.003], [0.759±0.004],
  )
]

가장 크게 기여하는 건 *데이터* 다. 같은 그룹 안에서 PCBA를 빼면 승률이 89.3 → 32.1로, 들뜬 상태 타깃을 빼고 S#sub[0]만 쓰면 28.6으로 떨어진다. 바이오어세이와 양자화학 들뜬 상태가 서로 다른 정보를 넣어 준다는 뜻이다. 손실 설계는 그보다 작지만 일관되게 돕는다. denoising 92.9 → 60.7, stereo 에지 78.6 → 53.6, decorrelation 92.9 → 67.9다.

#crit[🤔 다만 *채택된 설정이 모든 지표의 최적은 아니다.* STCH는 MoleculeACE RMSE가 0.627로 UW의 0.629보다 낮고, decorrelation을 꺼 버린 $w=0$은 0.626으로 더 낮다. 본문은 DWA를 빼면 나머지는 서로 노이즈 안이라고 적고 UW를 고른다. 타당한 선택이지만, 그렇다면 Polaris 승률(75.0 대 39.3)이 사실상 혼자 결정권을 쥔 셈이고, 그 승률은 3.2절에서 본 그 검정 기준으로 매긴 것이다.]

#crit[🤯 denoising을 빼면 두 벤치마크가 모두 나빠지는데, 정작 Discussion은 "Monroe는 좋은 conformation 예측기가 아니며 예측한 구조가 입력 conformer보다 낫지 않다"고 인정한다. 구조를 제대로 맞히지 못하는 보조 태스크가 표현 학습에는 도움이 된다는 뜻이다. 이유도 논문이 같이 적어 두었다. EW로 학습하면 denoising을 실제로 배우는데, 다운스트림이 훨씬 강해서 채택한 UW가 물성·바이오어세이 태스크에 우선순위를 내주기 때문이다. 3.3절에서 본 "UW가 모든 지표의 최적은 아니다"와 같은 자리를 가리킨다.]

=== 3.4 라벨이 더 적어지면?

4.6절이 support 비율을 1%까지 줄여 가며 본다. Polaris 평균 순위는 100%에서 Monroe 3.71 / MiniMol#sub[PFN] 5.82 / CheMeleon#sub[PFN] 11.46이던 것이, 50%에서 7.29 / 10.57 / 18.50, 10%에서 17.54 / 19.39 / 22.96, 1%에서는 23.29 / 23.79 / 24.36으로 수렴한다. 본문의 요약이 정확하다. *태스크당 라벨이 대략 100개 아래로 내려가면 인코더끼리 구별되지 않는다.*

#crit-note[🤔 이 결과는 1.1절의 문제 설정을 반쯤 되돌려 놓는다. 가장 아쉬운 구간, 즉 라벨이 정말 몇십 개뿐인 상황에서는 어떤 사전학습 인코더를 쓰든 비슷하다는 뜻이기 때문이다. Monroe의 이득은 라벨이 수백 개 있을 때 가장 크다.]

분포가 달라질 때는 어떨까. 4.5절이 Bemis–Murcko scaffold로 80/20을 갈라 다시 본다.#footnote[Polaris는 테스트 라벨을 공개하지 않아서, 공식 train 분할 안에서 scaffold 그룹을 나누고 태스크당 5회 반복했다. 모든 방법이 같은 분할을 쓴다. 28개 중 2개(Fang RPPB, Fang HPPB)는 제외되어 26개다.] 가장 가까운 학습 분자와의 평균 Tanimoto 유사도가 무작위 분할의 *0.532* 에서 *0.443* 으로 떨어지니 확실히 더 어려운 설정인데, Monroe는 여기서도 26개 태스크 전부에서 최고이거나 구별되지 않는다. AUROC 8개 태스크 평균 *0.853±0.034* 로 모든 지표에서 선두다.

앙상블도 효과가 있다. ablation 변형들을 멤버로 묶으면 $k=2$에서 평균 순위 3.18, $k=4$에서 2.86까지 내려가지만 $k=8$은 $k=4$보다 낫지 않다. 다른 모델(MiniMol#sub[PFN], CheMeleon#sub[PFN])까지 섞은 $k=10$이 2.68로 가장 좋다. 논문의 해석대로 이득은 멤버의 품질이 아니라 *오차의 다양성* 에서 온다.

=== 3.5 🤔 가장 좋은 숫자는 라이선스 게이트 뒤에 있다

초록은 다운스트림 예측기를 *TabPFNv3* 라고 쓴다. 그런데 Table 4의 해당 행 제목은 *TabPFN(v2)* 이고, 숫자도 다르다(RMSE 0.637 / cliff 0.740 대 본문 헤드라인 0.629 / 0.737). README가 이유를 설명해 준다. 논문이 보고한 v3 가중치는 ux.priorlabs.ai에 등록해 라이선스를 수락하고 API 토큰을 받아야 쓸 수 있고, `TABPFN_MODEL_VERSION`으로 `v3`\(기본값)과 `v2`를 고른다.

#gallery(
  cell(
    "fig-pfn",
    panel("monroe/eval/tabpfn.py", "@48fc84f", code-panel(read(src + "tabpfn_eval.py"),
      ((43, 46), (65, 70), (104, 108)),
      marks: ((44, 44, 1), (65, 70, 2), (107, 107, 1)),
      badges: ("44": 1, "66": 2, "107": 1),
    )),
    "PCA 없이 720차원 그대로, n_estimators 8, 온도 0.9",
    [#link("https://github.com/blazejba/Monroe/blob/48fc84f/monroe/eval/tabpfn.py")[blazejba/Monroe] (MIT). 발췌·주석: 리뷰어.],
  ),
  cell(
    "fig-val",
    panel("tabpfn/validation.py", "8.3.0", code-panel(read(src + "validation.py"),
      ((248, 255), (263, 264), (273, 279)),
      marks: ((254, 254, 2), (263, 264, 2), (273, 278, 3)),
      badges: ("254": 2, "273": 3),
    )),
    "특성 상한을 넘기면 예외를 던진다. 하드코딩된 설정은 v2 500, v2.5 2000",
    [Prior Labs #link("https://pypi.org/project/tabpfn/8.3.0/")[tabpfn 8.3.0] (Prior Labs License 1.2). 발췌·주석: 리뷰어.],
  ),
)

#mk(1) Monroe는 임베딩을 줄이지 않는다. 기본 앙상블 설정이 `pca_evr: 1.0`이라 *720차원이 그대로* TabPFN에 들어간다. #mk(2) 그런데 `ignore_pretraining_limits`를 넘기지 않으므로 기본값 `False`가 쓰이고, #mk(3) 그러면 특성 수가 상한을 넘을 때 예외가 난다. 상한은 모델 판본마다 다르고, 패키지에 하드코딩된 설정은 둘뿐이다. v2가 *500*, v2.5가 *2,000* 이다.#footnote[v2.5부터는 추론 설정이 체크포인트 안에 들어 있어서(`inference_config.py`의 주석), v3의 상한은 가중치를 받아야 알 수 있다. 다만 논문의 결과가 존재하는 이상 720보다는 큰 값일 것이다.]

#crit[🤔 그러니 README가 알려 준 대로 `TABPFN_MODEL_VERSION=v2`로 돌리면, 공개된 평가 코드는 720 > 500에서 예외를 내고 멈춘다. Table 4의 `TabPFN(v2)` 행은 그 코드 그대로는 재현되지 않는 셈이다(PCA를 켜거나 상한을 끄는 식으로 달리 돌렸을 것이다). 결과적으로 *등록 없이 그대로 돌릴 수 있는 경로가 없다.* Discussion 첫 문단이 "완전한 오픈소스 학습·추론 코드"를 내세우는 논문이고 실제로 가중치까지 MIT로 공개했기에 더 아쉬운 지점이다. 등록 없이 돌릴 수 있는 설정의 숫자를 Table 1에 함께 실어 주었다면 좋았겠다.]

== 4. Conclusion

Monroe는 "분자를 표의 한 행으로 바꾸고 나머지는 PFN에 맡긴다"는 단순한 구도를 끝까지 밀어붙여서, 두 벤치마크 모두에서 가장 좋은 방법이 되었다. 파인튜닝도 태스크별 튜닝도 없이 그렇게 했다는 점이 특히 인상적이다. 멀티태스크 1,152개를 UW 하나로 묶은 선택과, 입체화학을 보조 에지로 넣은 선택은 각각 ablation으로 값을 치렀다.

남는 질문들은 이렇다.

- *1위는 검정에 무관하지만 "전부"는 아니다.* 부록 D가 분산 이질성을 논증해 놓은 만큼, 두 기준을 함께 보고하는 편이 주장을 더 단단하게 만들었을 것이다.
- *라벨 100개 아래에서는 인코더가 구별되지 않는다.* 가장 라벨이 귀한 구간에서 사전학습의 이득이 사라지는 이유는 더 파 볼 만하다. TabPFN 쪽의 상한인지, 임베딩의 한계인지가 갈린다.
- *구조를 못 맞히는 denoising이 왜 돕는가.* 보조 태스크의 이득이 과제 수행이 아니라 표현의 제약에서 온다면, 더 싼 제약으로 같은 이득을 얻을 수 있을지 궁금하다.
- *부록 B는 어느 판의 모델인가.* 재현을 시도한다면 부록이 아니라 체크포인트의 `config.json`을 봐야 한다.

여기까지 읽어 주셔서 고맙다. 도움이 되었기를 바라고, 틀린 곳이나 다르게 읽은 부분이 있다면 알려 주시면 좋겠다.

== References

+ #link("https://arxiv.org/abs/2608.18982")[Monroe: A Molecular Foundation Model for In-Context Probabilistic Inference] — Banaszewski & Fitzgibbon, arXiv:2608.18982 (2026), NeurIPS 2026
+ #link("https://github.com/blazejba/Monroe")[blazejba/Monroe] — 공식 저장소. 대조 기준 커밋 `48fc84f` (MIT)
+ #link("https://doi.org/10.1038/s41586-024-08328-6")[Accurate predictions on small data with a tabular foundation model] — Hollmann 외, Nature 637, 319–326 (2025)
+ #link("https://doi.org/10.1021/acs.jcim.5c01609")[Practically Significant Method Comparison Protocols for Machine Learning in Small Molecule Drug Discovery] — Ash 외, J. Chem. Inf. Model. 65(18), 9398–9411 (2025)
+ #link("https://doi.org/10.1021/acs.jcim.2c01073")[Exposing the Limitations of Molecular Machine Learning with Activity Cliffs] — van Tilborg 외, J. Chem. Inf. Model. 62(23), 5938–5951 (2022). MoleculeACE
+ #link("https://openaccess.thecvf.com/content_cvpr_2018/papers/Kendall_Multi-Task_Learning_Using_CVPR_2018_paper.pdf")[Multi-Task Learning Using Uncertainty to Weigh Losses for Scene Geometry and Semantics] — Kendall 외, CVPR 2018
+ #link("https://openreview.net/forum?id=xm6YD62D1Ub")[VICReg: Variance-Invariance-Covariance Regularization for Self-Supervised Learning] — Bardes 외, ICLR 2022
+ #link("https://doi.org/10.26434/chemrxiv-2025-k4h7v")[Scalable Low-Energy Molecular Conformer Generation with Quantum Mechanical Accuracy] — Nikitin 외, ChemRxiv (2025). LoQI 보조 에지
+ #link("https://arxiv.org/abs/2508.06199")[Benchmarking Pretrained Molecular Embedding Models For Molecular Representation Learning] — Praski 외, arXiv:2508.06199 (2025)
+ #link("https://doi.org/10.1021/acs.jcim.0c00740")[PubChemQC PM6: Data Sets of 221 Million Molecules with Optimized Molecular Geometries and Electronic Properties] — Nakata 외, J. Chem. Inf. Model. 60(12), 5891–5899 (2020)
+ #link("https://openreview.net/forum?id=Zc2aIcucwc")[Towards Foundational Models for Molecular Learning on Large-Scale Multi-Task Datasets] — Beaini 외, ICLR 2024. PM6·PCBA 라벨 출처
+ #link("https://proceedings.mlr.press/v202/ma23c.html")[Graph Inductive Biases in Transformers without Message Passing] — Ma 외, ICML 2023. GRIT

#html.elem("p", attrs: (class: "rv-credit"))[*Built with PriorLabs-TabPFN.* 이 글의 코드 발췌는 #link("https://github.com/blazejba/Monroe")[blazejba/Monroe] (MIT, #link("code/LICENSE.txt")[사본])와 #link("https://pypi.org/project/tabpfn/")[tabpfn] 패키지(Prior Labs License 1.2 제10조에 따라 이 문구를 표시하며 #link("code/LICENSE-tabpfn.txt")[사본]을 함께 둔다)에서 가져왔다. 형식은 Ramith Hettiarachchi의 #link("https://ramith.fyi/posts/2023-02-10-esm-2-evolutionary-scale-prediction-of-atomic-level-protein-structure-with-a-language-model/")[ESM-2 리뷰]를 본떴다.]

#review-scripts()
