import random

# ShoQuiz data stored in the script
SHOQUIZ_DATA = {
    "פ.ג.ע": ["encountering", "meeting", "reaching"],
    "פ.ר.ע": ["leading", "ignoring", "neglecting"],
    "ש.ב.ת": ["ceasing", "resting"],
    "י.ס.פ": ["adding", "increasing"],
    "ק.ש.ש": ["gathering", "assemble", "collecting"],
    "ג.ר.ע": ["diminishing", "restraining", "keeping back"],
    "כ.ב.ד": ["being heavy", "hard"],
    "ש.ע.ה": ["looking", "gazing", "regarding"],
    "פ.ו.צ": ["scattering", "spreading"],
    "א.ו.צ": ["pressing", "urging", "hurrying"],
    "כ.ל.ה": ["completing", "accomplishing", "finishing"],
    "ל.ב.נ": ["making bricks"],
    "ח.ט.א": ["sinning", "wrongdoing", "missing"],
    "נ.צ.ב": ["standing", "upright"],
    "ב.א.ש": ["being hated", "disgusted", "smelly"],
    "ר.ע.ע": ["being bad", "evil"],
    "ג.א.ל": ["redeeming", "ransoming", "avenging"],
    "נ.ש.א": ["lifting up", "carrying"],
}

def run_shoquiz():
    """Runs the ShoQuiz test in the terminal."""
    questions = list(SHOQUIZ_DATA.keys())  # List of shoresh
    random.shuffle(questions)  # Shuffle questions each time
    incorrect_answers = {}

    print("🔵 Welcome to ShoQuiz! Answer the meanings of the shoresh words.")
    print("Type the correct meaning (one is enough). Press Enter to submit.\n")

    for shoresh in questions:
        correct_answers = SHOQUIZ_DATA[shoresh]
        user_answer = input(f"❓ What does '{shoresh}' mean? ").strip().lower()

        if any(user_answer == ans.lower() for ans in correct_answers):
            print("✅ Correct!\n")
        else:
            print(f"❌ Incorrect! The correct answers are: {', '.join(correct_answers)}\n")
            incorrect_answers[shoresh] = user_answer  # Store incorrect answers

    print("\n🔎 Quiz finished!")
    if incorrect_answers:
        print("❌ You got these wrong:")
        for shoresh, ans in incorrect_answers.items():
            print(f"  - {shoresh}: Your answer -> {ans}, Correct -> {', '.join(SHOQUIZ_DATA[shoresh])}")
    else:
        print("🎉 Perfect score! You got everything right!")

if __name__ == "__main__":
    run_shoquiz()