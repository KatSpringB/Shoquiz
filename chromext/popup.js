let shoquizData = null;
let quizQuestions = [];
let currentIndex = 0;
let incorrectAnswers = {};

document.getElementById('shoquizFile').addEventListener('change', async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    const text = await file.text();
    shoquizData = JSON.parse(text);
    document.getElementById('menu').style.display = 'block';
});

function startStudy() {
    const studyDiv = document.getElementById('study');
    studyDiv.innerHTML = '<h2>Study Mode</h2>';
    for (const [shoresh, details] of Object.entries(shoquizData.questions)) {
        studyDiv.innerHTML += `<p><b>${shoresh}</b>: ${details.answers.join(', ')}</p>`;
    }
    studyDiv.style.display = 'block';
}

function startQuiz() {
    quizQuestions = Object.entries(shoquizData.questions).sort(() => Math.random() - 0.5);
    currentIndex = 0;
    incorrectAnswers = {};
    document.getElementById('quiz').style.display = 'block';
    showQuestion();
}

function showQuestion() {
    if (currentIndex >= quizQuestions.length) return showResults();
    const [shoresh, details] = quizQuestions[currentIndex];
    const prompt = details.prompts[Math.floor(Math.random() * details.prompts.length)];
    document.getElementById('question').innerText = prompt;
    document.getElementById('feedback').innerText = '';
    document.getElementById('answer').value = '';
}

function submitAnswer() {
    const [shoresh, details] = quizQuestions[currentIndex];
    const userAnswer = document.getElementById('answer').value.trim().toLowerCase();
    if (details.answers.some(ans => ans.toLowerCase() === userAnswer)) {
        document.getElementById('feedback').innerText = 'Correct!';
    } else {
        document.getElementById('feedback').innerText = `Incorrect. Correct: ${details.answers.join(', ')}`;
        incorrectAnswers[shoresh] = { given: userAnswer, correct: details.answers };
    }
    currentIndex++;
    setTimeout(showQuestion, 1000);
}

function showResults() {
    const quizDiv = document.getElementById('quiz');
    quizDiv.innerHTML = '<h2>Quiz Results</h2>';
    if (Object.keys(incorrectAnswers).length === 0) {
        quizDiv.innerHTML += '<p>Perfect score! Great job!</p>';
    } else {
        for (const [shoresh, { given, correct }] of Object.entries(incorrectAnswers)) {
            quizDiv.innerHTML += `<p>${shoresh}: You said '${given}', correct: ${correct.join(', ')}</p>`;
        }
    }
}
document.getElementById('studyBtn').addEventListener('click', startStudy);
document.getElementById('quizBtn').addEventListener('click', startQuiz);
document.getElementById('submitBtn').addEventListener('click', submitAnswer);

document.getElementById('shoquizFile').addEventListener('change', async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    const text = await file.text();
    shoquizData = JSON.parse(text);
    document.getElementById('menu').style.display = 'block';
});